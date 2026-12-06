import assert from "node:assert/strict";
import { mkdirSync, writeFileSync, readFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import {
  getV03IsolatedDecoder,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { menuInstruction } from "./r02-stateful.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { NativeTrader } from "./v03-native-fills.js";

export async function overlap(
  x: SettlementHarness,
  users: NativeTrader[],
  at: (side: "long" | "short", shard: number) => RiskPage,
) {
  const dir = x.dir + "/partial";
  mkdirSync(dir);
  const starts = await Promise.all(
    users.map(async (u) =>
      getV03IsolatedDecoder(6).decode(await x.read(u.position)),
    ),
  );
  const before = await Promise.all(
    x.makers.map(async (m) =>
      v.getMakerLaneDecoder().decode(await x.read(m.lane)),
    ),
  );
  const oldCash = v.getCashLedgerDecoder().decode(await x.read(x.ledger));
  const vault = await x.token(x.vault);
  const pairs = users.map((_, i) =>
    i % 2 ? x.makers.slice(1) : x.makers.slice(0, 2),
  );
  const instructions = await Promise.all(
    users.map(async (u, i) => {
      const makers = pairs[i];
      const ix = await x.order(
        true,
        1n,
        110n,
        undefined,
        false,
        [at("long", u.shard), ...makers.map((m) => at("short", m.shard))],
        {
          traderSigner: u.signer,
          isolatedMargin: u.margin,
          isolatedPosition: u.position,
          nominees: makers,
        },
      );
      return menuInstruction(
        ix,
        109n,
        [0n, 0n],
        [
          [1, 0, 0],
          [0, 1, 0],
        ],
      );
    }),
  );
  let ready = 0,
    go!: () => void;
  const barrier = new Promise<void>((r) => (go = r)),
    h = await openCanonicalRpcHarness(
      process.env.RIVALT_RPC_URL!,
      process.env.RIVALT_WS_URL!,
      dir,
      {
        deferFinality: true,
        computeUnitLimit: () => 1400000,
        heapSize: () => 262144,
        payerFor: (l) => users[Number(l.split(" ").at(-1))].signer,
        beforeBroadcast: async () => {
          if (++ready === users.length) go();
          await barrier;
        },
      },
    );
  try {
    await Promise.all(
      instructions.map((ix, i) => h.h.send("overlap " + i, [ix])),
    );
    await h.flush();
    const c = v.getCashLedgerDecoder().decode(await x.read(x.ledger));
    assert.equal(c.activeAtoms, oldCash.activeAtoms - BigInt(users.length));
    assert.equal(c.feeAtoms, oldCash.feeAtoms + BigInt(users.length));
    assert.equal(await x.token(x.vault), vault);
    for (const [i, u] of users.entries()) {
      const p = getV03IsolatedDecoder(6).decode(await x.read(u.position));
      assert.equal(p.cash, starts[i].cash - 1n);
      assert.equal(p.core.q, starts[i].core.q + 1n);
      assert.equal(p.core.basis, (i % 2 ? 99n : 98n) * 10n ** 12n);
    }
    for (const [i, m] of x.makers.entries())
      assert.equal(
        v.getMakerLaneDecoder().decode(await x.read(m.lane)).consumedAsk -
          before[i].consumedAsk,
        i === 2 ? 0n : 4n,
      );
    const rows = h.checks.map((check, i) => {
      const hist = JSON.parse(
        readFileSync(dir + "/transaction-" + i + ".json", "utf8"),
      );
      const msg = hist.transaction.message,
        h = msg.header;
      const writable: Address[] = msg.accountKeys.filter(
        (_: Address, j: number) =>
          j < h.numRequiredSignatures - h.numReadonlySignedAccounts ||
          (j >= h.numRequiredSignatures &&
            j < msg.accountKeys.length - h.numReadonlyUnsignedAccounts),
      );
      const ix = msg.instructions[0],
        candidate = pairs[Number(String(check.label).split(" ").at(-1))];
      return {
        label: check.label,
        signature: check.signature,
        slot: hist.slot,
        candidates: candidate.map((m) => m.id),
        unused: [candidate[1].lane, candidate[1].record, candidate[1].position],
        fee: msg.accountKeys[ix.accounts[8]],
        ledger: msg.accountKeys[ix.accounts[9]],
        writable,
        cu: check.computeUnits,
        bytes: check.bytes,
        keys: msg.accountKeys.length,
        loaded: JSON.parse(
          readFileSync(dir + "/simulation-" + i + ".json", "utf8"),
        ).value.loadedAccountsDataSize,
        latencyMs: check.signedToConfirmedMs,
      };
    });
    let pairsChecked = 0,
      different = 0;
    for (let i = 0; i < rows.length; i++)
      for (let j = 0; j < i; j++) {
        const a = rows[i],
          b = rows[j];
        assert(
          [a.fee, a.ledger].every(
            (k) => a.writable.includes(k) && b.writable.includes(k),
          ),
        );
        pairsChecked++;
        if (a.candidates[0] !== b.candidates[0]) {
          different++;
          const shared = x.makers[1];
          for (const k of [shared.lane, shared.position, shared.record])
            assert(a.writable.includes(k) && b.writable.includes(k));
        }
      }
    assert.equal(different, 16);
    assert.equal(pairsChecked, 28);
    const signatures = new Set(rows.map((r) => r.signature));
    const trace = readFileSync(process.env.RIVALT_AGAVE_QUEUE_TRACE!, "utf8")
      .split("\n")
      .map((s) => s.split(/\s+/))
      .filter((v) => signatures.has(v[3]));
    assert.equal(new Set(trace.map((r) => r[3])).size, 8);
    writeFileSync(
      dir + "/results.json",
      x.serialized({ rows, trace, pairsChecked, different }),
    );
  } finally {
    go();
    h.ws.close();
  }
}
