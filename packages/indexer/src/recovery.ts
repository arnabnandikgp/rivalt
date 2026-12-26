import assert from "node:assert/strict";
import * as v from "@rivalt/sdk/v03";
import * as privateProfile from "../../sdk/src/generatedRecovery/index.js";
import { programData } from "./v03-program-data.js";

type Receipt = {
  transaction: { signatures: string[] };
  meta: { err: unknown; logMessages: string[] };
};
type State = {
  epoch: bigint;
  revision: bigint;
  sequence: bigint;
  status: "pending" | "escalated" | "resumed";
  paidUnits: bigint;
};

/** Replay finalized receipts in ledger order from the fresh isolated deployment.
 * A claim transfer changes cash. Only the governance event can mark this
 * projection resumed. The current bank remains authoritative for admission. */
export function recoveryHistory(receipts: Iterable<Receipt>) {
  const markets = new Map<string, State>();
  const seen = new Set<string>();
  for (const { transaction, meta } of receipts) {
    const signature = transaction.signatures[0];
    assert(signature);
    if (meta.err !== null || seen.has(signature)) continue;
    seen.add(signature);
    for (const { bytes } of programData(meta, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS)) {
      const matches = (tag: ArrayLike<number>) => bytes.subarray(0, 8).equals(Buffer.from(tag));
      if (matches(v.CLAIM_CHANGED_EVENT_DISCRIMINATOR)) {
        const e = v.parseClaimChangedEvent(bytes);
        const state = markets.get(e.domain + "/" + e.market);
        if (state && state.status !== "resumed" && e.resourceDelta < 0n) {
          assert.equal(e.schema, 7);
          state.paidUnits -= e.resourceDelta;
        }
        continue;
      }
      const pending = matches(v.DEFAULT_RECORDED_EVENT_DISCRIMINATOR);
      const escalation = matches(v.DEFAULT_RECOVERY_ENTERED_EVENT_DISCRIMINATOR);
      if (!pending && !escalation && !matches(privateProfile.ISOLATED_RESUMED_EVENT_DISCRIMINATOR)) continue;
      const e = pending ? v.parseDefaultRecordedEvent(bytes) : escalation ?
        v.parseDefaultRecoveryEnteredEvent(bytes) : privateProfile.parseIsolatedResumedEvent(bytes);
      assert.equal(e.schema, 7);
      const key = e.domain + "/" + e.market;
      const prev = markets.get(key);
      if (pending) {
        assert(!prev || prev.status === "resumed");
        assert.equal(e.epoch, (prev?.epoch ?? 0n) + 1n);
      } else {
        assert(prev && prev.epoch === e.epoch && prev.status !== "resumed");
        if (escalation) assert.equal(prev.status, "pending");
      }
      assert(!prev || (prev.revision + 1n === e.policyRevision && prev.sequence < e.riskSequence));
      markets.set(key, {
        status: pending ? "pending" : escalation ? "escalated" : "resumed",
        epoch: e.epoch, revision: e.policyRevision, sequence: e.riskSequence,
        paidUnits: pending ? 0n : prev!.paidUnits,
      });
    }
  }
  return markets;
}
