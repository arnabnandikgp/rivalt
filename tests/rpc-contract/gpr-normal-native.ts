/** Two distinct fee payers and two independent lanes trade in the same market. */
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import type { AddressLookupTableAccount, Keypair } from "@solana/web3.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";

export async function normalBursts(
  dir: string,
  tables: AddressLookupTableAccount[],
  signers: Keypair[],
  registry: Address | undefined,
  refresh: () => Promise<void>,
  build: (who: number, buy: boolean) => Promise<Instruction>,
  verify: (wave: number, buy: boolean) => Promise<void>,
) {
  assert.equal(signers.length, 2);
  assert.notEqual(signers[0].address, signers[1].address);
  const tracePath = process.env.RIVALT_AGAVE_QUEUE_TRACE;
  assert(tracePath);
  const path = dir + "/gpr-native";
  mkdirSync(path);
  let arrivals = 0,
    release = () => {},
    gate = Promise.resolve(),
    start = 0;
  const harness = await openCanonicalRpcHarness(
    process.env.RIVALT_RPC_URL!,
    process.env.RIVALT_WS_URL!,
    path,
    {
      deferFinality: true,
      finalityTimeoutMs: 90000,
      lookupTables: () => tables,
      computeUnitLimit: () => 1400000,
      heapSize: () => 256 * 1024,
      payerFor: (label) => signers[Number(label.split(" ").at(-1))],
      beforeBroadcast: async () => {
        if (++arrivals === 2) {
          start = performance.now();
          release();
        }
        await gate;
      },
    },
  );
  const waves = [];
  try {
    for (let wave = 0; wave < 8; wave++) {
      const buy = wave % 2 === 0;
      const ix = [await build(0, buy), await build(1, buy)];
      await refresh();
      arrivals = 0;
      gate = new Promise<void>((resolve) => {
        release = resolve;
      });
      try {
        await Promise.all(
          ix.map((instruction, i) =>
            harness.h.send("burst " + wave + " " + i, [instruction]),
          ),
        );
      } finally {
        release();
      }
      assert.equal(arrivals, 2);
      waves.push({ wave, buy, confirmedMs: performance.now() - start });
      await verify(wave, buy);
    }
    await harness.flush();
    const trace = readFileSync(tracePath, "utf8")
      .trim()
      .split("\n")
      .map((l) => l.trim().split(/\s+/));
    const rows = harness.checks.map((check, i) => {
      const tx = JSON.parse(
        readFileSync(path + "/transaction-" + i + ".json", "utf8"),
      );
      const sim = JSON.parse(
        readFileSync(path + "/simulation-" + i + ".json", "utf8"),
      ).value;
      assert.equal(tx.transaction.signatures[0], check.signature);
      assert.equal(tx.meta.err, null);
      const msg = tx.transaction.message,
        hdr = msg.header;
      const writable: string[] = msg.accountKeys
        .filter(
          (_: string, n: number) =>
            n < hdr.numRequiredSignatures - hdr.numReadonlySignedAccounts ||
            (n >= hdr.numRequiredSignatures &&
              n < msg.accountKeys.length - hdr.numReadonlyUnsignedAccounts),
        )
        .concat(tx.meta.loadedAddresses?.writable ?? []);
      const label = String(check.label).split(" ");
      assert.equal(msg.accountKeys[0], signers[Number(label[2])].address);
      if (registry) {
        assert(
          [...msg.accountKeys, ...tx.meta.loadedAddresses.readonly].includes(
            registry,
          ),
        );
        assert(!writable.includes(registry));
      }
      const events = trace.filter((e) => e[3] === check.signature);
      for (const stage of ["admitted", "assigned", "worker"])
        assert(
          events.some((e) => e[1] === stage),
          stage,
        );
      return {
        wave: Number(label[1]),
        trader: Number(label[2]),
        signature: check.signature,
        slot: tx.slot,
        bytes: check.bytes,
        cu: check.computeUnits,
        accounts: check.loadedAccounts,
        writable,
        loaded: sim.loadedAccountsDataSize,
        assigned: events.filter((e) => e[1] === "assigned").map((e) => e[4]),
        signedToConfirmedMs: check.signedToConfirmedMs,
      };
    });
    assert.equal(rows.length, 16);
    writeFileSync(
      path + "/result.json",
      JSON.stringify({ waves, rows, registry: registry ?? null }, null, 2),
    );
  } finally {
    harness.ws.close();
  }
}
