import { boundedDispatch } from "./dispatch.js";
import type { fundingObservation } from "@rivalt/sdk/v03-funding";
type Observation = ReturnType<typeof fundingObservation>;

/** Each process has its own authorized key. Bank time determines the
 * alternating window. A common source outage cannot be repaired by voting. */
export function sampleWindow(observation: Observation, phase: 0 | 1) {
  const { time, interval } = observation;
  if (time < 0n || (interval !== 5n && interval !== 30n) || (phase !== 0 && phase !== 1))
    throw RangeError("Invalid reporter clock or phase");
  const window = time / interval;
  return window % 2n === BigInt(phase) ? time : (window + 1n) * interval;
}

export function compareObservations(a: Observation, b: Observation) {
  if (b.time < a.time || b.slot < a.slot || b.time - a.time >= a.interval || b.slot - a.slot > 800n)
    return "peer-out-of-window" as const;
  return a.source === b.source && a.economics === b.economics
    ? "agreed" as const : "source-disagreement" as const;
}

/** Reconcile at most one original per market per round. Re-read after
 * finality before advancing any epoch. A blocked market gets no tight retry. */
export async function fundingRound<T>(ids: readonly number[], step: (market: number) => Promise<T>) {
  if (!ids.length || ids.length > 32 || ids.some(i => !Number.isInteger(i) || i < 0 || i > 0xffffffff)
    || new Set(ids).size !== ids.length) throw RangeError("Invalid market set");
  const outcomes = new Array<{ market: number; result?: T; error?: string }>(ids.length);
  await boundedDispatch(ids.map(String), async id => {
    const market = Number(id);
    const i = ids.indexOf(market);
    try { outcomes[i] = { market, result: await step(market) }; }
    catch (error) { outcomes[i] = { market, error: error instanceof Error ? error.message : "Unavailable" }; }
  });
  return outcomes;
}
