import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { getV03MarginDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { clearingSchema } from "./v03-profile.js";
import { CrossCandidateIndex } from "../../packages/indexer/src/v03-cross-candidates.js";
import type { WireRpc } from "./wire.js";

/** Read all financial inputs from one finalized bank, then bind that bank to its block hash. */
export function checkCrossSnapshots(
  rpc: WireRpc,
  flush: () => Promise<void>,
  dir: string,
  margin: Address,
  markets: { id: number; market: Address; state: Address; risk: Address }[],
) {
  const index = new CrossCandidateIndex(),
    results: object[] = [];
  const check = async (label: string, refresh = false) => {
    await flush();
    const keys = [margin, ...markets.flatMap((m) => [m.state, m.risk])];
    const response = await rpc.call("getMultipleAccounts", [
      keys,
      { encoding: "base64", commitment: "finalized" },
    ]);
    const slot = response.context.slot;
    const block = await rpc.call("getBlock", [
      slot,
      { commitment: "finalized", transactionDetails: "none", rewards: false },
    ]);
    assert(block?.blockhash);
    const bytes = response.value.map(
      (a: { data: [string, string]; owner: Address }) => {
        assert.equal(a.owner, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
        return Buffer.from(a.data[0], "base64");
      },
    );
    const ma = getV03MarginDecoder(clearingSchema).decode(bytes[0]);
    const dependencies = markets.map((m, i) => {
      const state = v.getMarketStateDecoder().decode(bytes[1 + i * 2]),
        risk = getV03MarketRiskEntryDecoder(clearingSchema).decode(bytes[2 + i * 2]);
      assert.equal(state.market, m.market);
      assert.equal(risk.market, m.market);
      assert.equal(risk.marketId, m.id);
      assert.equal(state.version, ma.version);
      return { risk, marketRevision: state.revision };
    });
    const fence = { slot, blockhash: block.blockhash };
    const result = index.observe(margin, fence, ma, dependencies, refresh);
    results.push({
      label,
      fence,
      sequence: ma.sequence,
      cash: ma.cash,
      slots: ma.slots.map((s) => [s.market, s.q, s.trading, s.funding]),
      ...result,
      allocations: [...result.allocations],
    });
    writeFileSync(
      dir + "/cross-candidates.json",
      JSON.stringify(
        results,
        (_k, v) => (typeof v === "bigint" ? v.toString() : v),
        2,
      ),
    );
    return result;
  };
  return { index, check };
}
