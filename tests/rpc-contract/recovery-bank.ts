import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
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
  return {
    async capture() {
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
      const end = Date.now() + 60_000;
      while ((await rpc.call("getSlot", [{ commitment: "finalized" }])) < last.slot) {
        assert(Date.now() < end, "checkpoint did not finalize");
        await delay(250);
      }
      for (const { slot, hash } of snapshots) {
        assert.equal(await block(slot, "finalized"), hash);
      }
      for (const [i, { lines }] of snapshots.entries()) {
        writeFileSync(c.dir + "/observation-" + i + ".txt", lines.join("\n") + "\n", { flag: "wx" });
      }
    },
  };
}
