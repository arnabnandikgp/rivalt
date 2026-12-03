import { describe, expect, it } from "vitest";
import {
  allocatePublishedFundingSide,
  type PublishedFundingCurve,
} from "./funding-impact.js";
import { fundingTargetLots } from "./v03-funding.js";

const curve = (anchor: bigint, baseLimit = 2n): PublishedFundingCurve => ({
  anchor,
  baseLimit,
  inventory: 0n,
  buyConsumed: 0n,
  sellConsumed: 0n,
  shape: {
    mode: 1,
    ttlSlots: 800,
    target: 0n,
    skewStep: 1n,
    skewTick: 0n,
    longCap: 8n,
    shortCap: 8n,
    bids: [{ endLots: 8n, offset: 0n, slope: 1n }],
    asks: [{ endLots: 8n, offset: 0n, slope: 1n }],
  },
});
describe("successor impact reporting", () => {
  it("rounds both sides up to executable lots at fractional oracle prices", () => {
    expect(fundingTargetLots(150n, 100_000_000n)).toBe(2n);
    expect(fundingTargetLots(100n, 100_000_000n)).toBe(1n);
    for (let n = 1n; n < 40n; n++)
      for (const price of [1_500_000n, 2_000_000n, 13_250_000n]) {
        const q = fundingTargetLots(n, price);
        expect(
          q * price >= n * 1_000_000n && (q - 1n) * price < n * 1_000_000n,
        ).toBe(true);
      }
    expect(() => fundingTargetLots(101n, 1n)).toThrow();
  });
  it("matches exhaustive two-maker compositions with slope and independent lane caps", () => {
    const markets = [curve(100n, 2n), curve(101n, 3n), curve(98n, 4n)];
    for (const side of [0, 1] as const)
      for (let target = 1; target <= 9; target++) {
        const all: bigint[] = [];
        for (let a = 0; a <= 2; a++)
          for (let b = 0; b <= 3; b++)
            for (let c = 0; c <= 4; c++) {
              const sizes = [a, b, c];
              if (a + b + c !== target || sizes.filter((n) => n > 0).length > 2)
                continue;
              all.push(
                sizes.reduce(
                  (sum, n, i) =>
                    sum +
                    BigInt(n) * markets[i].anchor +
                    (side === 0 ? 1n : -1n) * BigInt((n * (n - 1)) / 2),
                  0n,
                ),
              );
            }
        const best = allocatePublishedFundingSide(
          markets,
          BigInt(target),
          side,
        );
        expect(best?.gross ?? null).toEqual(
          all.length
            ? all.reduce((x, y) => ((side === 0 ? x < y : x > y) ? x : y))
            : null,
        );
      }
    const capped = { ...curve(100n, 0n), inventory: 1n };
    expect(allocatePublishedFundingSide([capped], 1n, 0)?.gross).toBe(100n);
    expect(allocatePublishedFundingSide([capped], 1n, 1)).toBeNull();
  });
});
