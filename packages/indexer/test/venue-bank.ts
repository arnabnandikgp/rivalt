/** Decode private, sequential bank data independently of the scenario's rows. */
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { createHash } from "node:crypto";
import { getBase58Encoder, getBase58Decoder, getTransactionDecoder, getCompiledTransactionMessageDecoder } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { getV03IsolatedDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import * as u from "@rivalt/sdk/unified";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { programData } from "../src/v03-program-data.js";
import { recoveryHistory } from "../src/recovery.js";

const path = process.argv[2];
const get = (file: string) => JSON.parse(readFileSync(file, "utf8"));
const clearing = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const b58 = (s: string) => Buffer.from(getBase58Encoder().encode(s));
const names = new Map<string, string>();
for (const file of ["unified", "recovery"]) {
  const idl = get("idl/clearing-" + file + ".json");
  assert.equal(idl.address, clearing);
  for (const { name, discriminator } of idl.instructions) {
    const tag = Buffer.from(discriminator).toString("hex");
    assert(!names.has(tag));
    names.set(tag, name);
  }
}
const application = process.argv[3];
const venue = application ? null : get(path + "/venue.json");
const signatures = new Set<string>();
const digest = createHash("sha256");
const counts: Record<string, number[]> = {};
let committed = 0;

function readSeries(dir: string, stats: any[] | undefined, count = stats?.length ?? 0) {
  assert(count > 0);
  for (const prefix of ["transaction", "wire"]) {
    const files = readdirSync(dir).filter(n => n.startsWith(prefix + "-") && n.endsWith(".json"));
    assert.equal(files.length, count, dir + " " + prefix);
  }
  const series = [];
  for (let i = 0; i < count; i++) {
    const tx = get(dir + "/transaction-" + i + ".json");
    const wire = get(dir + "/wire-" + i + ".json");
    const signature = tx.transaction.signatures[0];
    assert(signature && signature === wire.signature && !signatures.has(signature));
    signatures.add(signature);
    assert.equal(tx.version, 1);
    assert.equal(wire.version, tx.version);
    if (stats) {
      assert.equal(signature, stats[i].signature);
      assert.deepEqual(tx.meta.err, stats[i].error);
      assert.equal(wire.label, stats[i].label);
    }
    const raw = Buffer.from(wire.wireBase64, "base64");
    const signed = getTransactionDecoder().decode(raw);
    const compiled = getCompiledTransactionMessageDecoder().decode(signed.messageBytes);
    assert.equal(compiled.version, 1);
    assert.equal(raw.length, wire.wireBytes);
    const { accountKeys, instructions } = tx.transaction.message;
    assert.deepEqual(compiled.staticAccounts, accountKeys);
    assert.deepEqual(Object.values(signed.signatures).map(s => getBase58Decoder().decode(s!)), tx.transaction.signatures);
    assert.equal(compiled.lifetimeToken, tx.transaction.message.recentBlockhash);
    assert.equal(compiled.numInstructions, instructions.length);
    const failed = tx.meta.err !== null;
    const at = tx.meta.err?.InstructionError?.[0];
    if (failed) assert(Number.isInteger(at) && at >= 0 && at < instructions.length);
    else committed++;
    const ops: string[] = [];
    for (const [j, ix] of instructions.entries()) {
      const original: (typeof compiled.instructionPayloads)[number] = compiled.instructionPayloads[j];
      assert.equal(compiled.instructionHeaders[j].programAccountIndex, ix.programIdIndex);
      assert.deepEqual(Array.from(original.instructionAccountIndices ?? []), ix.accounts);
      const bytes = b58(ix.data);
      assert.deepEqual(Buffer.from(original.instructionData ?? []), bytes);
      if (accountKeys[ix.programIdIndex] !== clearing) continue;
      const name = names.get(bytes.subarray(0, 8).toString("hex"));
      assert(name, "unknown clearing instruction");
      const row = counts[name] ??= [0, 0, 0, 0];
      row[!failed ? 0 : j < at ? 1 : j === at ? 2 : 3]++;
      ops.push(name);
    }
    digest.update(JSON.stringify(tx));
    series.push({ tx, label: wire.label, ops });
  }
  return series;
}

function bank() {
  const { frames, keys: k, boundaries, count } = venue;
  const { rows, arm } = get(path + "/r05.json");
  const series = readSeries(path, undefined, count);
  assert.equal(boundaries.length, rows.length);
  assert.equal(new Set(k.actors).size, k.actors.length);
  assert.equal(frames.at(-1).end, count);
  assert(frames.length > 1 && frames[0].end > 0);
  assert.equal(k.market, 8);
  const history = [];
  const states = [];
  let previous = "";
  let wallet: bigint[] = [];
  let fees = 0n, poolChanges = 0n;
  let resources = 0n, claims = 0n, external = 0n;
  const frameDigest = createHash("sha256");
  for (const [i, { end, slot, tokenSlot, hash, tokenHash }] of frames.entries()) {
    assert(hash && tokenHash && (slot !== tokenSlot || hash === tokenHash));
    frameDigest.update(JSON.stringify(frames[i]));
    const { image, funds } = get(path + "/frame-" + end + ".json");
    assert.equal(image.context.slot, slot);
    assert.equal(funds.context.slot, tokenSlot);
    const { tx, label, ops } = series[end - 1];
    assert(slot >= tx.slot && tokenSlot >= slot);
    if (i) {
      assert.equal(end, frames[i - 1].end + 1);
      assert(tx.slot > frames[i - 1].tokenSlot);
      history.push(tx);
    }
    const accounts = new Map<string, Buffer>();
    for (const { pubkey, account } of image.value) {
      assert.equal(account.owner, clearing);
      assert(!accounts.has(pubkey) && !account.executable);
      accounts.set(pubkey, Buffer.from(account.data[0], "base64"));
    }
    const data = (key: string) => {
      const value = accounts.get(key);
      assert(value, "missing account " + key);
      return value;
    };
    const balances = funds.value.map((a: any) => {
      assert.equal(a.owner, "TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");
      return Buffer.from(a.data[0], "base64").readBigUInt64LE(64);
    });
    assert.equal(balances.length, k.tokens.length);
    const fingerprint = createHash("sha256").update(JSON.stringify([
      image.value.sort((a: any, b: any) => a.pubkey.localeCompare(b.pubkey)), funds.value,
    ])).digest("hex");
    if (i && tx.meta.err) assert.equal(fingerprint, previous, "non-atomic refusal " + label);
    frameDigest.update(fingerprint);
    previous = fingerprint;
    if (i) for (const [j, key] of k.tokens.entries()) {
      const index = tx.transaction.message.accountKeys.indexOf(key);
      const amount = (list: any[]) => BigInt(list.find(x => x.accountIndex === index)?.uiTokenAmount.amount ?? 0);
      const delta = amount(tx.meta.postTokenBalances) - amount(tx.meta.preTokenBalances);
      assert.equal(balances[j] - wallet[j], delta, label + " SPL delta");
    }
    wallet = balances;
    const checkpoint = boundaries.indexOf(end);
    if (checkpoint >= 0) {
      const lines = readFileSync(path + "/observation-" + checkpoint + ".txt", "utf8").trim().split("\n");
      const [domain, market, observed] = lines.shift()!.split(" ");
      assert.equal(domain, b58(k.domain).toString("hex"));
      assert(+market === k.market && +observed >= slot);
      assert.equal(lines.length, accounts.size);
      const expected = [...accounts].map(([key, value]) =>
        [b58(key).toString("hex"), b58(clearing).toString("hex"), 0, value.toString("hex")].join(" "));
      assert.deepEqual(lines.sort(), expected.sort(), "independent register image");
    }
    const positions = k.actors.map((key: string) => {
      if (!accounts.has(key)) return null;
      const { core, cash } = getV03IsolatedDecoder(7).decode(data(key));
      const { q, basis, trading, funding, checkpoint, reservations } = core;
      assert("openOrders" in core);
      return { q, basis, trading, funding, checkpoint, cash, reservations, orders: core.openOrders };
    });
    const ledger = v.getCashLedgerDecoder().decode(data(k.ledger));
    const policy = getV03MarketRiskEntryDecoder(7).decode(data(k.risk));
    const shard = v.getSettlementShardDecoder().decode(data(k.settlement));
    assert.equal(shard.market, k.market);
    assert.equal(shard.domain, k.domain);
    assert.equal(ledger.domain, k.domain);
    const pending = k.fees.reduce((n: bigint, key: string) =>
      n + getFeeCounterDecoder().decode(data(key)).pendingAtoms, 0n);
    const journal = accounts.has(k.journal) ? v.getInsuranceJournalDecoder().decode(data(k.journal)) : null;
    const progress = accounts.has(k.progress) ? v.getLiquidationSettlementDecoder().decode(data(k.progress)) : null;
    const fills = new Map<string, ReturnType<typeof v.parseFillAppliedEvent>>();
    let routes = 0;
    if (i && !tx.meta.err) for (const { bytes } of programData(tx.meta, clearing)) {
      const matches = (tag: ArrayLike<number>) => bytes.subarray(0, 8).equals(Buffer.from(tag));
      if (matches(v.ROUTE_EXECUTED_EVENT_DISCRIMINATOR)) {
        const e = v.parseRouteExecutedEvent(bytes);
        assert(e.schema === 7 && e.market === k.market && e.domain === k.domain);
        fees += e.fee;
        routes++;
      }
      if (matches(v.CLAIM_CHANGED_EVENT_DISCRIMINATOR)) {
        const e = v.parseClaimChangedEvent(bytes);
        assert(e.schema === 7 && e.market === k.market && e.domain === k.domain);
        poolChanges += e.resourceDelta;
      }
      if (matches(v.FLAT_DEFAULT_INSURED_EVENT_DISCRIMINATOR)) {
        const e = v.parseFlatDefaultInsuredEvent(bytes);
        assert(e.schema === 7 && e.market === k.market && e.domain === k.domain);
        assert.equal(e.custodyAtoms, balances[0]);
        assert.equal(e.sourceAtoms, balances[1]);
        poolChanges += e.faceUnits;
      }
      if (matches(v.ADL_PAIR_CLOSED_EVENT_DISCRIMINATOR)) {
        const e = v.parseAdlPairClosedEvent(bytes);
        assert(e.schema === 7 && e.market === k.market && e.domain === k.domain);
        assert.equal(e.closedLots, 1n);
        assert.equal(e.sacrifice, (e.epoch === 1n ? 20n : 10n) * 10n**12n);
        assert.equal(e.claimsDelta - e.resourcesDelta + e.externalDelta, 0n);
        poolChanges += e.resourcesDelta;
        assert.equal(poolChanges, e.poolAfter);
      }
      if (matches(v.WITHDRAWAL_COLLECTION_EVENT_DISCRIMINATOR)) {
        const e = v.parseWithdrawalCollectionEvent(bytes);
        assert(e.market === k.market && e.domain === k.domain && e.dustCredit === 0n);
        poolChanges += e.poolCredit;
      }
      const journalDelta = matches(v.COHORT_TAKEN_OVER_EVENT_DISCRIMINATOR) ? v.parseCohortTakenOverEvent(bytes)
        : matches(v.RECEIPT_MEMBER_SETTLED_EVENT_DISCRIMINATOR) ? v.parseReceiptMemberSettledEvent(bytes)
        : matches(v.RECEIPT_FINALIZED_EVENT_DISCRIMINATOR) ? v.parseReceiptFinalizedEvent(bytes) : undefined;
      if (journalDelta) {
        assert(journalDelta.market === k.market && journalDelta.domain === k.domain);
        claims += journalDelta.journalT;
        resources += journalDelta.journalS;
        external += journalDelta.journalX;
      }
      if (matches(v.FILL_APPLIED_EVENT_DISCRIMINATOR)) {
        const e = v.parseFillAppliedEvent(bytes);
        assert(e.schema === 7 && e.market === k.market);
        fills.set(e.position, e);
      }
    }
    if (i && !tx.meta.err) assert.equal(routes, ops.filter(name => name === "execute_best" || name === "execute_route").length);
    for (const [position, e] of fills) {
      const p = positions[k.actors.indexOf(position)];
      assert(p);
      for (const field of ["q", "basis", "trading", "funding", "cash", "checkpoint"] as const)
        assert.equal(p[field], e[field], label + " fill event " + field);
    }
    const replay = recoveryHistory([...history, ...history]);
    const incident = replay.get(k.domain + "/" + k.market);
    assert.equal(replay.size, policy.defaultEpoch ? 1 : 0);
    if (policy.defaultEpoch) {
      assert(incident);
      assert.equal(incident.epoch, policy.defaultEpoch);
      assert.equal(incident.revision, policy.riskPolicyVersion);
      assert.equal(incident.status, ["resumed", "pending", "escalated"][policy.settlementStatus]);
    }
    states.push({
      label: i ? label : "initial", error: i ? tx.meta.err : null, ops: i ? ops : [],
      check: rows[checkpoint]?.label, positions, pending, fees, poolChanges, balances, claims, resources, external,
      ledger, shard, journal, progress, incident, status: policy.settlementStatus, epoch: policy.defaultEpoch,
    });
  }
  assert.deepEqual(states.filter(s => s.check).map(s => s.check), rows.map((r: any) => r.label));
  return { states, arm, frameDigest: frameDigest.digest("hex") };
}

function firmBook() {
  const dir = path + "/fills";
  const book = get(dir + "/firm.json");
  assert.deepEqual([book.generation, book.sequence], ["3", "4"]);
  const main = readSeries(dir, book.stats);
  const updates = readSeries(dir + "/reprice", book.updates);
  assert.equal(updates.length, 1);
  assert.equal(updates[0].label, "update binding anchor after signing");
  const moves = main.filter(x => x.label === "move first ask after all eight signatures");
  const native = readSeries(dir + "/native", undefined, 40);
  const routes = [];
  for (const [folder, rows] of [[dir, main], [dir + "/native", native]] as const) {
    for (const [i, {tx, label, ops}] of rows.entries()) {
      if (tx.meta.err || !ops.some(op => op.startsWith("execute_"))) continue;
      const events = (meta: typeof tx.meta, tag: ArrayLike<number>) =>
        programData(meta, clearing).filter(x => x.bytes.subarray(0, 8).equals(Buffer.from(tag)));
      const route = (meta: typeof tx.meta) => {
        const all = events(meta, u.ROUTE_EXECUTED_EVENT_DISCRIMINATOR);
        assert.equal(all.length, 1);
        return u.parseRouteExecutedEvent(all[0].bytes);
      };
      const simulation = get(folder + "/simulation-" + i + ".json");
      assert.equal(simulation.value.err, null);
      const before = route({ logMessages: simulation.value.logs, err: null });
      const after = route(tx.meta);
      assert.equal(after.trader, before.trader);
      assert.equal(after.nonce, before.nonce);
      assert.equal(after.slot, BigInt(tx.slot));
      assert.equal(ops.length, 1);
      const ix = tx.transaction.message.instructions.find((ix: {programIdIndex: number}) =>
        tx.transaction.message.accountKeys[ix.programIdIndex] === clearing);
      const data = b58(ix.data);
      const decoded = ops[0] === "execute_best_of_menu"
        ? u.getExecuteBestOfMenuInstructionDataDecoder().decode(data)
        : ops[0] === "execute_route" ? u.getExecuteRouteInstructionDataDecoder().decode(data)
        : u.getExecuteBestInstructionDataDecoder().decode(data);
      const { genesis, expirySlot, expiryTime, ...intent } = decoded.intent;
      assert.equal(intent.nonce, after.nonce);
      assert(intent.buy && intent.schema === 7 && intent.market === 0);
      assert.equal(intent.quantity, after.lots);
      assert(after.fee <= intent.maxFee && after.net <= intent.allIn);
      if (folder !== dir) assert.deepEqual([intent.quantity, intent.allIn, intent.maxFee], [6n, 625n, 1n]);
      const terms = { policy: ops[0], intent, menu: "menu" in decoded ? decoded.menu : null };
      const fills = events(tx.meta, u.FILL_APPLIED_EVENT_DISCRIMINATOR)
        .map(x => u.parseFillAppliedEvent(x.bytes));
      routes.push({ signature: tx.transaction.signatures[0], label, simulated: before.net,
        previewSlot: simulation.context.slot, terms, after, fills });
    }
  }
  assert.equal(routes.length, 42);
  return { routes, moves: moves.map(x => x.tx.slot), anchorSlot: updates[0].tx.slot };
}

const base = venue ? path + "/../" : path + "/";
for (const name of application === "lanes" ? [""] : ["", "risk-inputs", "reserves"]) {
  const dir = base + name;
  readSeries(dir, get(dir + (name ? "/summary.json" : "/custody.json")).stats);
}
const cross: object[] = [];
const deficit: object[] = [];
const suites: Record<string, string[]> = {
  shock: ["cross-session"], cross: ["cross-session"], local: ["durable-orders", "funding"], packed: ["durable-orders"],
  settlement: ["durable-orders", "settlement"],
  backstop: ["durable-orders", "committed-backstop", "backstop"],
  takeover: ["committed-maker"], adl: ["emergency-pair"], insured: ["individual-insurance"],
};
const firm = application === "firm" ? firmBook() : undefined;
if (application === "lanes") {
  readSeries(base + "maker-wire", get(base + "maker-wire/summary.json").checks);
  readSeries(base + "funded-lane", get(base + "funded-lane/custody.json").stats);
  for (const suffix of ["custody-replay.json", "maker-wire/postgres.json", "funded-lane/custody-replay.json"])
    assert(get(base + suffix));
} else if (application === "capital") {
  readSeries(base + "fills", get(base + "fills/summary.json").stats);
  assert(get(base + "custody-replay.json") && get(base + "risk-inputs/replay.json"));
} else if (application && !firm) {
  assert(suites[application]);
  for (const suffix of ["custody-replay.json", "risk-inputs/replay.json", "fills/portfolio-replay.json"])
    assert(get(base + suffix));
}
if (application && suites[application]) for (const name of ["fills", ...suites[application]]) {
  const dir = base + name;
  // The individual insured takeover has common SQL projections and direct
  // fixture assertions only. It lacks a scenario-specific SQL replay.
  if (name !== "individual-insurance") assert(get(dir + "/replay.json"));
  if (name === "fills") {
    // The intervening signed publication uses its own RPC client. The
    // primary fixture's stats omit it.
    const [update] = readSeries(dir + "/reprice", undefined, 1);
    assert.equal(update.label, "price-only update after original wallet simulation");
    assert.equal(update.tx.meta.err, null);
  }
  const summary = get(dir + "/summary.json");
  const series = readSeries(dir, summary.stats);
  if (name === "cross-session") for (const { tx } of series) {
    if (tx.meta.err) continue;
    for (const { bytes } of programData(tx.meta, clearing)) {
      if (!bytes.subarray(0, 8).equals(Buffer.from(v.CROSS_DEBT_COLLECTED_EVENT_DISCRIMINATOR))) continue;
      const e = v.parseCrossDebtCollectedEvent(bytes);
      const rows = e.margin === summary.unresolved.margin ? cross
        : application === "shock" && e.margin === summary.shock.margin ? deficit : undefined;
      if (!rows) continue;
      rows.push({ market: e.market, atoms: e.atoms, cash: e.cash, debt: e.remainingDebt,
        credit: e.poolCredit, dust: e.dustCredit, step: e.step, slot: tx.slot, id: tx.transaction.signatures[0] });
    }
  }
}
const result = venue ? bank() : null;
console.log(JSON.stringify({ result, firm, cross, ...(application === "shock" && { deficit }), names: [...names.values()], counts, signed: signatures.size,
  committed, digest: digest.digest("hex") },
  (_, value) => typeof value === "bigint" ? String(value) : value));
