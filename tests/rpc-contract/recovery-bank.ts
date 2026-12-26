import assert from "node:assert/strict";
import { readdirSync, writeFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import type { Address } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "@rivalt/sdk/v03";
import type { SettlementHarness } from "./v03-fills-rpc.js";

/** Small private banks only. A provider's list cannot certify completeness. */
export function recoveryBank(c: SettlementHarness, market: number) {
  const { rpc } = c.main;
  const hex = (address: Address) => Buffer.from(c.e(address)).toString("hex");
  const snapshots: { slot: number; hash: string; lines: string[] }[] = [];
  const block = async (slot: number, commitment: "confirmed" | "finalized") => {
    const b = await rpc.call("getBlock", [
      slot,
      { commitment, transactionDetails: "none", rewards: false },
    ]);
    assert(b?.blockhash);
    return b.blockhash as string;
  };
  // VQ uses one sequential writer. Observe a prestate and every send, even
  // refusals between named recovery scans. Retain no key material here.
  const frames: { end: number; slot: number; hash: string; tokenSlot: number; tokenHash: string }[] = [];
  const boundaries: number[] = [];
  const original = c.h.send;
  let keys: object | undefined;
  return {
    async track(actors: () => Address[], settlement: Address, risk: Address, fees: readonly Address[],
      wallets: Address[], progress?: Address) {
      if (process.env.RIVALT_VENUE !== "1") return;
      assert(!keys);
      const insurance = await c.k("ins_vault", c.num(market), c.e(c.mint));
      const tokens = [c.vault, insurance, ...wallets];
      const journal = await c.k("ins_journal", c.e(c.domain), c.num(market), c.zero);
      keys = { market, domain: c.domain, ledger: c.ledger, settlement, risk, fees, tokens, journal, progress };
      const frame = async () => {
        const end = readdirSync(c.dir).filter(file => /^wire-\d+\.json$/.test(file)).length;
        if (frames.length) assert.equal(end, frames.at(-1)!.end + 1, "one writer per bank");
        const image = await rpc.call("getProgramAccounts", [clearing,
          { commitment: "confirmed", encoding: "base64", withContext: true }]);
        const slot = image.context.slot;
        const funds = await rpc.call("getMultipleAccounts", [tokens,
          { commitment: "confirmed", encoding: "base64", minContextSlot: slot }]);
        const tokenSlot = funds.context.slot;
        frames.push({ end, slot, hash: await block(slot, "confirmed"),
          tokenSlot, tokenHash: await block(tokenSlot, "confirmed") });
        writeFileSync(c.dir + "/frame-" + end + ".json",
          c.serialized({ image, funds }), { flag: "wx" });
      };
      await frame();
      c.h.send = async (...args) => {
        const result = await original(...args);
        await frame();
        return result;
      };
      // The receiver can be created during the scenario.
      Object.defineProperty(keys, "actors", { enumerable: true, get: actors });
    },
    async capture() {
      if (keys) boundaries.push(frames.at(-1)!.end);
      const response = await rpc.call("getProgramAccounts", [
        clearing,
        { commitment: "confirmed", encoding: "base64", withContext: true },
      ]);
      const slot: number = response.context.slot;
      assert(Number.isSafeInteger(slot) && slot > (snapshots.at(-1)?.slot ?? 0));
      const lines = [hex(c.domain) + " " + market + " " + slot];
      for (const { pubkey, account } of response.value) {
        assert.equal(account.owner, clearing);
        assert.equal(account.executable, false);
        assert.equal(account.data[1], "base64");
        lines.push(
          [hex(pubkey), hex(account.owner), 0, Buffer.from(account.data[0], "base64").toString("hex")].join(" "),
        );
      }
      snapshots.push({ slot, hash: await block(slot, "confirmed"), lines });
    },
    async finalize() {
      const last = snapshots.at(-1);
      assert(last);
      c.h.send = original;
      const end = Date.now() + 60_000;
      while ((await rpc.call("getSlot", [{ commitment: "finalized" }])) < Math.max(last.slot, frames.at(-1)?.tokenSlot ?? 0)) {
        assert(Date.now() < end, "checkpoint did not finalize");
        await delay(250);
      }
      for (const { slot, hash } of snapshots) {
        assert.equal(await block(slot, "finalized"), hash);
      }
      if (keys) {
        for (const { slot, hash, tokenSlot, tokenHash } of frames) {
          assert.equal(await block(slot, "finalized"), hash);
          assert.equal(await block(tokenSlot, "finalized"), tokenHash);
        }
        writeFileSync(c.dir + "/venue.json", c.serialized({
          keys, frames, boundaries, count: c.main.checks.length,
        }), { flag: "wx" });
      }
      for (const [i, { lines }] of snapshots.entries()) {
        writeFileSync(c.dir + "/observation-" + i + ".txt", lines.join("\n") + "\n", { flag: "wx" });
      }
    },
  };
}
