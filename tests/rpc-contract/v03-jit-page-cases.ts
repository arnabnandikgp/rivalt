import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import {
  AccountRole,
  address,
  getI128Decoder,
  getU128Decoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import type { Keypair, AddressLookupTableAccount } from "@solana/web3.js";
import { FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import {
  prepareIsolatedPages,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { programData } from "../../packages/indexer/src/v03-program-data.js";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";
import type { WireRpc } from "./wire.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import {getV03IsolatedDecoder} from "@rivalt/sdk/v03-preparation";
const cellCashUnit=clearingSchema>=3?quoteUnits.perAtom:1n;

type Fixture = {
  dir: string;
  main: Awaited<ReturnType<typeof openCanonicalRpcHarness>>;
  rpc: WireRpc;
  payer: Keypair;
  owner: Keypair;
  trader: Address;
  makers: { position: Address; record: Address; shard: number }[];
  tables: AddressLookupTableAccount[];
  pages: RiskPage[];
  tracked: Address[];
  read: (key: Address) => Promise<Buffer>;
  prepare: (page: RiskPage) => Promise<void>;
  prepareTable: (ix: Instruction) => Promise<void>;
  captureRiskPages: (name: string) => Promise<void>;
  checkMaintenance: (positions: Address[], tracked: Address[]) => Promise<void>;
  order: (
    buy: boolean,
    qty: bigint,
    net: bigint,
    exact: bigint[] | undefined,
    coverage: RiskPage[],
    which: number[],
  ) => Promise<Instruction>;
  onReprice: (label: string, sequence: bigint) => void;
  resetPrice: () => Promise<void>;
};

function readCell(buffer: Buffer, start: number) {
  return {
    members: buffer.readUInt32LE(start),
    generation: buffer.readBigUInt64LE(start + 4),
    q: getI128Decoder().decode(buffer, start + 12),
    w: getI128Decoder().decode(buffer, start + 28),
    cash: getU128Decoder().decode(buffer, start + 44),
  };
}

async function staleNominee(f: Fixture, ix: Instruction, record: Address) {
  const clockKey = address("SysvarC1ock11111111111111111111111111111111");
  const keys = [
    ...new Set([
      clockKey,
      ...ix.accounts!.map((m) => m.address),
      ...f.tables.map((t) => t.key.address),
      f.payer.address,
    ]),
  ];
  const response = await f.rpc.call("getMultipleAccounts", [
    keys,
    { encoding: "base64", commitment: "finalized" },
  ]);
  assert(response.value.every(Boolean));
  const svm = forkFundingBank({ keys, accounts: response.value });
  const clock = svm.getClock();
  const observed = Buffer.from(
    response.value[keys.indexOf(clockKey)].data[0],
    "base64",
  );
  clock.slot = observed.readBigUInt64LE(0);
  clock.unixTimestamp = observed.readBigInt64LE(32);
  svm.setClock(clock);
  const { tx } = await signBankTransaction(
    svm,
    f.payer,
    [ix],
    [f.owner],
    f.tables,
  );
  const preview = svm.simulateTransaction(tx);
  assert(!(preview instanceof FailedTransactionMetadata), preview.toString());
  const raw = svm.getAccount(record);
  assert(raw.exists);
  const r = v.getExecutionRecordDecoder().decode(raw.data);
  assert(r.cohortGeneration === 1n && r.indexed === 1);
  const changed = v
    .getExecutionRecordEncoder()
    .encode({ ...r, cohortGeneration: 2n });
  svm.setAccount({ ...raw, data: Uint8Array.from(changed) });
  const snapshot = () =>
    ix
      .accounts!.filter((m) => m.role === AccountRole.WRITABLE)
      .map((m) => {
        const a = svm.getAccount(m.address);
        assert(a.exists);
        return Buffer.from(a.data);
      });
  const before = snapshot();
  const rejection = svm.sendTransaction(tx);
  assert(rejection instanceof FailedTransactionMetadata);
  assertInstructionError(
    svmInstructionError(rejection),
    6023,
    "stale candidate generation",
  );
  assert.deepEqual(snapshot(), before);
  return {
    error: 6023,
    accountsCompared: before.length,
    cellGeneration: "1",
    injectedRecordGeneration: "2",
  };
}

export async function qualifySharedPageRoutes(f: Fixture) {
  const { main, pages, makers } = f;
  const initial = await Promise.all(f.tracked.map(f.read));
  const all = [0, 1, 2];
  const best = await f.order(true, 2n, 205n, undefined, pages, all);
  const shared = pages.find(
    (p) => p.side === "short" && p.shard === makers[0].shard && p.index === 0n,
  );
  assert(
    shared &&
      makers[2].shard === shared.shard &&
      makers[1].shard !== shared.shard,
  );
  const common = await riskPageAddress(shared);
  assert.deepEqual(
    best.accounts!.filter((m) => m.address === common).map((m) => m.role),
    [AccountRole.WRITABLE],
  );
  await f.prepareTable(best);
  const intent = v
    .getExecuteBestInstructionDataDecoder()
    .decode(best.data!).intent;
  const duplicate = {
    ...best,
    data: v.getExecuteBestInstructionDataEncoder().encode({
      intent: {
        ...intent,
        candidates: [
          intent.candidates[0],
          intent.candidates[0],
          intent.candidates[2],
        ],
      },
    }),
  };
  await main.h.send(
    "route refuse repeated logical maker with shared pages",
    [duplicate],
    [f.owner],
    6025,
  );
  assert.deepEqual(await Promise.all(f.tracked.map(f.read)), initial);

  const read = (stem: string, index: number) =>
    JSON.parse(
      readFileSync(f.dir + "/" + stem + "-" + index + ".json", "utf8"),
    );
  const outcome = async (label: string) => {
    await main.flush();
    const i = main.checks.findIndex((c) => c.label === label);
    assert(i >= 0);
    return {
      actual: read("transaction", i).meta,
      simulation: read("simulation", i).value,
      stats: main.checks[i],
    };
  };
  // C moves from short page 1 to 0. B still has a fully prepared offer at 109.
  const incomplete = await f.order(
    true,
    1n,
    110n,
    undefined,
    pages.filter(
      (p) =>
        p !== shared &&
        (p.side === "long" ||
          p.shard === makers[1].shard ||
          p.shard === makers[2].shard),
    ),
    [1, 2],
  );
  const miss = "route reject newly missing best destination";
  f.onReprice(miss, 1n);
  await main.h.send(miss, [incomplete], [f.owner]);
  const missing = await outcome(miss);
  assert.equal(missing.simulation.err, null);
  assertInstructionError(missing.actual.err?.InstructionError?.[1], 6022, miss);
  assert.deepEqual(await Promise.all(f.tracked.map(f.read)), initial);
  await f.resetPrice();

  await main.h.send(
    "route atomic rollback with shared cells",
    [best, best],
    [f.owner],
    6025,
  );
  assert.deepEqual(await Promise.all(f.tracked.map(f.read)), initial);
  const live = "route JIT crosses prepared page after simulation";
  f.onReprice(live, 3n);
  await main.h.send(live, [best], [f.owner]);
  const confirmed = await outcome(live);
  const member = (logs: string[], position: Address) => {
    const events = programData(
      { err: null, logMessages: logs },
      v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    )
      .filter((x) =>
        x.bytes
          .subarray(0, 8)
          .equals(Buffer.from(v.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR)),
      )
      .map((x) => v.parseTickMembershipChangedEvent(x.bytes))
      .filter((x) => x.position === position);
    assert.equal(events.length, 1);
    const a = events[0].after;
    assert(a.__option === "Some");
    return a.value;
  };
  assert.equal(
    member(confirmed.simulation.logs, makers[2].position).pageId,
    1n,
  );
  const contributions = [0, 2].map((i) =>
    member(confirmed.actual.logMessages, makers[i].position),
  );
  assert(
    contributions.every(
      (r) => r.pageId === 0n && r.offset === 63 && r.generation === 1n,
    ),
  );
  const bytes = await f.read(common);
  const start = 41 + 63 * 60;
  const cell = readCell(bytes, start);
  // Reprice executed A at 98 and C at 97. Each short has 600 funded atoms.
  assert.deepEqual(
    [cell.members, cell.generation, cell.q, cell.w, cell.cash],
    [2, 1n, -2n, -1395n * quoteUnits.perAtom, 1200n * cellCashUnit],
  );
  assert.equal(v.getRiskTickPageDecoder().decode(bytes).occupied, 1n << 63n);
  await f.captureRiskPages("open");
  await f.checkMaintenance([makers[0].position, makers[2].position], f.tracked);

  const closePages = pages.filter(
    (p) => p.side === "long" || p.shard === shared.shard,
  );
  const close = await f.order(false, 2n, 194n, [1n, 1n], closePages, [0, 2]);
  const stale = await staleNominee(f, close, makers[2].record);
  const aLive = getV03IsolatedDecoder(clearingSchema).decode(await f.read(makers[0].position));
  const previous = { ...shared };
  const input = {
    market: 0,
    shard: shared.shard,
    width: 10_937_500n,
    position: { ...aLive.core, cash: aLive.cash, fundedRemainder: aLive.fundedRemainder },
    funding: [0n, 0n] as const,
    feeCeiling: 0n,
    oldPage: previous,
  };
  const wide = prepareIsolatedPages(
    [{ ...input, delta: [1n, 2n], price: [1n, 10n ** 15n] }],
    8,
    clearingSchema,
  );
  assert.equal(wide.kind, "narrow-search");
  const narrow = prepareIsolatedPages(
    [{ ...input, delta: [2n, 2n], price: [98_000_000n, 98_000_000n] }],
    2,
    clearingSchema,
  );
  assert(narrow.kind === "prepared");
  const opposite = narrow.pages.find((p) => p.side === "long");
  assert(opposite && opposite.index === -1n);
  await f.prepare(opposite);
  const traderOld = pages.filter((p) => p.side === "long");
  const reversal = await f.order(
    false,
    2n,
    195n,
    [2n],
    [...traderOld, ...narrow.pages],
    [0],
  );
  const flipLabel = "route signed explicit maker reversal";
  await main.h.send(flipLabel, [reversal], [f.owner]);
  const flip = await outcome(flipLabel);
  const full = member(flip.actual.logMessages, makers[0].position);
  assert.deepEqual(
    [full.q, full.pageId, full.side, full.w],
    [1n, -1n, 0, -502n * quoteUnits.perAtom],
  );
  const old = readCell(await f.read(common), start);
  assert.deepEqual(
    [old.members, old.q, old.w, old.cash],
    [1, -1n, -697n * quoteUnits.perAtom, 600n * cellCashUnit],
  );
  const next = readCell(
    await f.read(await riskPageAddress(opposite)),
    41 + full.offset * 60,
  );
  assert.deepEqual(
    [next.members, next.q, next.w, next.cash],
    [1, 1n, full.w, 600n * cellCashUnit],
  );
  // Close the remaining matched positions with actual trades through both funded makers.
  const traderPage: RiskPage = { ...traderOld[0], side: "short", index: 1n };
  await f.prepare(traderPage);
  const againstC = await f.order(
    false,
    1n,
    96n,
    [1n],
    [traderPage, shared],
    [2],
  );
  await main.h.send("route close remaining short maker", [againstC], [f.owner]);
  const flat = "route explicit close remaining long maker";
  const againstA = await f.order(
    true,
    1n,
    99n,
    [1n],
    [traderPage, opposite],
    [0],
  );
  await main.h.send(flat, [againstA], [f.owner]);
  const closed = await outcome(flat);
  assert.equal(closed.actual.err, null);
  const retired = await f.read(common),
    after = readCell(retired, start);
  assert.deepEqual(
    [after.members, after.generation, after.q, after.w, after.cash],
    [0, 1n, 0n, 0n, 0n],
  );
  assert.equal(v.getRiskTickPageDecoder().decode(retired).occupied, 0n);
  await f.captureRiskPages("end");
  const evidence = {
    stats: main.checks,
    missing: missing.stats.signature,
    filled: confirmed.stats.signature,
    stale,
    reversal: flip.stats.signature,
    closed: closed.stats.signature,
    simulatedPage: "1",
    actualPage: "0",
    sharedMembers: 2,
  };
  writeFileSync(
    f.dir + "/summary.json",
    JSON.stringify(
      evidence,
      (_, x) => (typeof x === "bigint" ? String(x) : x),
      2,
    ),
  );
}
