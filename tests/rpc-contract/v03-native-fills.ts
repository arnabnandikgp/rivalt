/** Time simultaneous economic instructions on a native validator, retaining each signed write set. */
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
export type NativeTrader = {
  signer: Keypair;
  margin: Address;
  position: Address;
  record: Address;
  shard: number;
};
export type FillBurst =
  "explicit-one-lane" | "explicit-three-lanes" | "jit-three-candidates" | "menu-8" | "menu-16";
export async function measureNativeFills(
  dir: string,
  traders: NativeTrader[],
  build: (s: NativeTrader, i: number, kind: FillBurst) => Promise<Instruction>,
  refresh: () => Promise<void>,
  verify: (kind: FillBurst, winners: number[]) => Promise<void>,
  makerKeys: readonly (readonly Address[])[],
  listing?: {
    signer: Keypair;
    instruction: Instruction;
    verify(): Promise<void>;
  },
  afterSigning?: () => Promise<void>,
) {
  const path = dir + "/native";
  mkdirSync(path);
  let expected = traders.length;
  let waiting = 0,
    release: () => void = () => {},
    barrier: Promise<void> = Promise.resolve(),
    start = 0;
  const owners = new Map<string, Keypair>(),
    reports: object[] = [];
  const harness = await openCanonicalRpcHarness(
    process.env.RIVALT_RPC_URL!,
    process.env.RIVALT_WS_URL!,
    path,
    {
      deferFinality: true,
      finalityTimeoutMs: 60000,
      heapSize: () => 256 * 1024,
      computeUnitLimit: () => 1400000,
      payerFor: (label) => owners.get(label),
      beforeBroadcast: async () => {
        waiting++;
        if (waiting === expected) {
          await afterSigning?.();
          start = performance.now();
          release();
        }
        await barrier;
      },
    },
  );
  try {
    const kinds: FillBurst[] = [
      "explicit-one-lane",
      "explicit-three-lanes",
      "jit-three-candidates",
    ];
    if (process.env.RIVALT_MATCHED_MENUS === "1") {
      assert(!listing);
      kinds.push("menu-8", "menu-16");
    }
    const rounds = listing ? 4 : 1;
    for (let wave = 0; wave < rounds * kinds.length; wave++) {
      const round = Math.floor(wave / kinds.length);
      const kind = kinds[(wave + round) % kinds.length];
      const filename = listing ? kind + "-round-" + round : kind;
      const concurrentListing =
        wave === rounds * kinds.length - 1 ? listing : undefined;
      expected = traders.length + Number(Boolean(concurrentListing));
      await refresh();
      const instructions = await Promise.all(
        traders.map((s, i) => build(s, i, kind)),
      );
      waiting = 0;
      barrier = new Promise<void>((resolve) => {
        release = resolve;
      });
      const index = harness.checks.length;
      const operations = traders.map(async (t, i) => {
        const label = filename + " " + i;
        owners.set(label, t.signer);
        await harness.h.send(label, [instructions[i]]);
        return performance.now();
      });
      const listLabel = "list market during fills";
      let listed: Promise<void> | undefined;
      if (concurrentListing) {
        owners.set(listLabel, concurrentListing.signer);
        listed = harness.h
          .send(listLabel, [concurrentListing.instruction])
          .then(() => {});
      }
      let confirmed: number[];
      try {
        [confirmed] = await Promise.all([Promise.all(operations), listed]);
      } finally {
        release();
      }
      const elapsedMs = Math.max(...confirmed) - start;
      await harness.flush();
      const winners = traders.map((_, i) =>
        kind === "explicit-three-lanes" ? i % 3 : afterSigning && kind !== "explicit-one-lane" ? 1 : 0,
      );
      await verify(kind, winners);
      await concurrentListing?.verify();
      const rows = harness.checks.slice(index).map((check, i) => {
        const hist = JSON.parse(
          readFileSync(path + "/transaction-" + (index + i) + ".json", "utf8"),
        );
        const sim = JSON.parse(
          readFileSync(path + "/simulation-" + (index + i) + ".json", "utf8"),
        ).value;
        const msg = hist.transaction.message,
          head = msg.header,
          readonlyStart =
            msg.accountKeys.length - head.numReadonlyUnsignedAccounts;
        const write = msg.accountKeys
          .filter(
            (_: string, i: number) =>
              i < head.numRequiredSignatures - head.numReadonlySignedAccounts ||
              (i >= head.numRequiredSignatures && i < readonlyStart),
          )
          .concat(hist.meta.loadedAddresses.writable);
        const unused =
          (kind === "jit-three-candidates" || kind.startsWith("menu-")) && check.label !== listLabel
            ? makerKeys.filter((_, i) => i !== winners[0]).flatMap((keys) => [...keys])
            : [];
        assert(unused.every((k) => write.includes(k)));
        return {
          action: check.label === listLabel ? "list" : "fill",
          confirmationMs: check.signedToConfirmedMs,
          signature: String(check.signature),
          slot: hist.slot,
          bytes: Number(check.bytes),
          cu: Number(check.computeUnits),
          keys: Number(check.loadedAccounts),
          writable: write as string[],
          loaded: sim.loadedAccountsDataSize as number,
          unused,
        };
      });
      const trace = new Map(
        rows.map((r) => [
          r.signature,
          [] as { stage: string; worker: string }[],
        ]),
      );
      for (const line of readFileSync(
        process.env.RIVALT_AGAVE_QUEUE_TRACE!,
        "utf8",
      ).split("\n")) {
        const [, stage, , sig, worker] = line.trim().split(/\s+/);
        trace.get(sig)?.push({ stage, worker });
      }
      const workers = new Set<string>();
      let reassignments = 0;
      for (const events of trace.values()) {
        for (const stage of ["admitted", "assigned", "worker"])
          assert(
            events.some((r) => r.stage === stage),
            stage,
          );
        const assigns = events.filter((r) => r.stage === "assigned");
        reassignments += assigns.length - 1;
        assigns.forEach((e) => workers.add(e.worker));
      }
      const shared = rows[0].writable.filter((k) =>
        rows.every((r) => r.writable.includes(k)),
      );
      const range = (values: number[]) => [
        Math.min(...values),
        Math.max(...values),
      ];
      const fills = rows.filter((r) => r.action === "fill");
      assert.equal(fills.length, traders.length);
      const report = {
        kind,
        filename,
        round,
        warmup: Boolean(listing) && round === 0,
        concurrentListings: rows.length - fills.length,
        successful: fills.length,
        elapsedMs,
        confirmedPerSecond: (fills.length * 1000) / elapsedMs,
        workers: [...workers].sort(),
        reassignments,
        cu: range(fills.map((r) => r.cu)),
        bytes: range(fills.map((r) => r.bytes)),
        total: range(fills.map((r) => r.keys)),
        writable: range(fills.map((r) => r.writable.length)),
        loaded: range(fills.map((r) => r.loaded)),
        unusedLanePositionRecord: range(fills.map((r) => r.unused.length)),
        shared,
      };
      reports.push(report);
      writeFileSync(
        path + "/" + filename + ".json",
        JSON.stringify(
          { report, rows, trace: Object.fromEntries(trace) },
          null,
          2,
        ),
      );
      writeFileSync(path + "/results.json", JSON.stringify(reports, null, 2));
      console.log(JSON.stringify(report));
    }
  } finally {
    release();
    try {
      await harness.flush();
    } finally {
      harness.ws.close();
    }
  }
}
