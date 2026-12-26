import { expect, it } from "vitest";
import { address } from "@solana/kit";
import { fundingRound, compareObservations, sampleWindow } from "./funding-cohort.js";
import { allocatePublishedFundingSide, verifyFundingLegs } from "../../sdk/src/funding-impact.js";

const a = { source: address("11111111111111111111111111111111"), interval: 30n,
  slot: 44n, time: 60n, economics: "BTC/1/9" };
it("alternates by bank time and holds disagreements even with two available processes", () => {
  for (const interval of [5n, 30n]) {
    for (let time = 0n; time < 120n; time++) {
      const o = { ...a, time, interval };
      expect([sampleWindow(o, 0), sampleWindow(o, 1)].sort((x,y) => Number(x-y)))
        .toEqual([time, (time / interval + 1n) * interval]);
    }
  }
  expect(compareObservations(a, { ...a, slot: 45n })).toBe("agreed");
  expect(compareObservations(a, { ...a, slot: 43n })).toBe("peer-out-of-window");
  expect(compareObservations(a, { ...a, time: 90n })).toBe("peer-out-of-window");
  expect(compareObservations(a, { ...a, economics: "BTC/1/10" })).toBe("source-disagreement");
});

it("rechecks both sides against an enumerated two-lane book", () => {
  const levels = [{ endLots: 12n, offset: 1n, slope: 1n }];
  const shape = { mode: 1, ttlSlots: 20, target: 0n, skewStep: 1n, skewTick: 0n,
    longCap: 12n, shortCap: 12n, bids: levels, asks: levels };
  const curves = [100n, 101n].map(anchor => ({ anchor, shape, inventory: 0n, baseLimit: 10n,
    buyConsumed: 0n, sellConsumed: 0n }));
  for (const side of [0, 1] as const) for (let q = 1n; q <= 20n; q++) {
    const route = allocatePublishedFundingSide(curves, q, side)!;
    const cost = (n: bigint, k: bigint) => k * n + (side ? -1n : 1n) * n * (n+1n) / 2n;
    const totals = [];
    for (let i = 0n; i <= q; i++) if (i <= 10n && q-i <= 10n)
      totals.push(cost(i, 100n) + cost(q-i, 101n));
    expect(route.gross).toBe(totals.reduce((x,y) => (side ? x>y : x<y) ? x : y));
    verifyFundingLegs(curves, q, side, route);
    expect(() => verifyFundingLegs(curves, q, side, { ...route, gross: route.gross + 1n })).toThrow();
  }
  expect(allocatePublishedFundingSide(curves, 21n, 1)).toBeNull();
});

it("keeps independent steps moving and rereads one overdue epoch at a time", async () => {
  const sent: number[] = [];
  let cursor = 3;
  let original: number | undefined;
  for (let round = 0; round < 6; round++) {
    const results = await fundingRound([0,1,2], async id => {
      if (id === 0) throw Error("missing observation");
      if (id === 1) {
        if (original !== undefined) { cursor++; original = undefined; return "finalized"; }
        original = cursor;
        sent.push(original);
      }
      return "ready";
    });
    expect(results[2].result).toBe("ready");
    expect(results[0].error).toBe("missing observation");
  }
  expect(sent).toEqual([3,4,5]);
  await expect(fundingRound([1,1], async i => i)).rejects.toThrow();
});
it("allows a second market to finish while the first RPC is pending", async () => {
  let release!: () => void;
  const hold = new Promise<void>(resolve => { release = resolve; });
  const done: number[] = [];
  await fundingRound([0,1], async id => {
    if (id === 0) await hold;
    done.push(id);
    if (id === 1) release();
  });
  expect(done).toEqual([1,0]);
});
