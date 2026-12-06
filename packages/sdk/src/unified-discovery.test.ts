import { describe, it, expect } from "vitest";
import { discoverUnified } from "./unified-discovery.js";
import {
  prepareUnifiedAdmission,
  type PreviewRiskRow,
} from "./unified-admission.js";
import { bindingQuote } from "./binding-quote.js";
import type { BindingPublication } from "./generatedUnified/index.js";

const scale = 10n ** 12n;
const row = (q: bigint, entry: bigint, market = 0): PreviewRiskRow => ({
  market,
  q,
  basis: q * entry * scale,
  checkpoint: 0n,
  trading: 0n,
  funding: 0n,
  mark: 100n * scale,
  index: 0n,
  maintenanceBps: 500,
  initialBps: 1000,
  restricted: false,
});
describe("unified financial discovery", () => {
  it("respects a liquidation session even when every market is unrestricted", () => {
    const check = prepareUnifiedAdmission({cash: 100n, fraction: 0n, reserved: 0n, baseLimit: 8n, reduceOnly: true, rows: [row(1n, 100n)]}, 0);
    expect(check(1n, 100n, 1n)).toBe(false);
    expect(check(-2n, 200n, 1n)).toBe(false);
    expect(check(-1n, 100n, 1n)).toBe(true);
  });
  it("matches a direct balance-sheet calculation across reductions, reversals and restricted portfolio claims", () => {
    // Integral prices on these fills make a direct post-fill balance sheet exact even on a reversal.
    const low = (x: bigint, y: bigint) => (x < y ? x : y),
      abs = (n: bigint) => (n < 0n ? -n : n);
    const round = (n: bigint, d: bigint) => (n + d - 1n) / d;
    for (const restricted of [false, true])
      for (const old of [-3n, 0n, 2n])
        for (const cash of [1n, 7n, 31n, 93n]) {
          const a = {
            ...row(old, 93n),
            funding: -2n * scale,
            index: scale / 5n,
            restricted,
          };
          const other = { ...row(1n, 107n, 1), trading: 19n * scale };
          const check = prepareUnifiedAdmission(
            {
              rows: [a, other],
              cash,
              reserved: 1n,
              fraction: scale / 3n,
              baseLimit: 4n,
            },
            0,
            200,
          );
          const balance = (q: bigint, target: bigint, funded: bigint) => {
            const otherClaim = 12n * scale;
            const equity = funded + target + otherClaim;
            const usable = funded - scale + low(target, 0n);
            return {
              equity,
              usable,
              surplus: equity * 10000n - (abs(q) + 1n) * 100n * scale * 500n,
            };
          };
          for (const delta of [-4n, -2n, -1n, 1n, 2n, 4n])
            for (const price of [82n, 100n, 111n]) {
              const q = old + delta,
                reduces = abs(q) < abs(old) && q * old >= 0n,
                fee = 1n;
              const initialClaim =
                old * 7n * scale - 2n * scale - old * a.index;
              const afterClaim = initialClaim + delta * (100n - price) * scale;
              const before = balance(
                  old,
                  initialClaim,
                  cash * scale + scale / 3n,
                ),
                after = balance(
                  q,
                  afterClaim,
                  (cash - fee) * scale + scale / 3n,
                );
              const required =
                round((abs(q) + 1n) * 100n * 1000n, 10000n) +
                (reduces ? 0n : round(abs(q) * 100n * 200n, 10000n));
              const negative = (x: bigint) => low(x, 0n),
                withheld = (v: bigint) => (restricted ? v - negative(v) : 0n);
              const safe =
                reduces &&
                after.surplus >= before.surplus &&
                negative(after.equity) >= negative(before.equity) &&
                negative(after.usable) >= negative(before.usable) &&
                after.surplus - withheld(afterClaim) * 10000n >=
                  before.surplus - withheld(initialClaim) * 10000n &&
                negative(after.equity - withheld(afterClaim)) >=
                  negative(before.equity - withheld(initialClaim));
              const expected =
                abs(q) <= 4n &&
                cash - fee >= 1n &&
                (!restricted || reduces) &&
                (after.usable >= required * scale || safe);
              expect(check(delta, abs(delta) * price, fee)).toBe(expected);
            }
        }
  });
  it("excludes a deep unfunded lane and composes two disjoint executable quantities", () => {
    const maker = (
      id: number,
      cash: bigint,
      depth: bigint,
      available: bigint[],
    ) => {
      const check = prepareUnifiedAdmission(
        {
          cash,
          fraction: 0n,
          reserved: 0n,
          rows: [row(0n, 0n)],
          baseLimit: 100n,
        },
        0,
        200,
      );
      return {
        id,
        minimum: 1n,
        maximum: depth,
        quantityHints: available,
        executableGross: (lots: bigint) =>
          available.includes(lots) && check(-lots, lots * 100n, 0n)
            ? 100n * lots
            : null,
      };
    };
    const input = {
      quantity: 7n,
      buy: true,
      maxFee: 1n,
      allInLimit: 701n,
      makers: [
        maker(1, 0n, 100n, [7n]),
        maker(5, 53n, 4n, [4n]),
        maker(2, 42n, 3n, [3n]),
      ],
      admitsTrader: () => true,
    };
    const result = discoverUnified(input);
    expect(result.nominees).toEqual([2, 5]);
    expect(result.menu).toEqual([[3n, 4n, 0n]]);
    expect(result.best?.allIn).toBe(701n);
    expect(discoverUnified({ ...input, grossLimit: 699n }).best).toBeNull();
    expect(
      discoverUnified({ ...input, admitsTrader: () => false }).best,
    ).toBeNull();
  });
  it("integrates published marginal prices across previously consumed levels on either side", () => {
    const regions = [
      { end: 3, offset: 1, slope: 1 },
      { end: 7, offset: 4, slope: 2 },
    ];
    const terms = {
      asks: regions,
      bids: regions,
      shortCap: 8n,
      longCap: 8n,
      ttlSlots: 60,
      family: 2,
    };
    const p = { active: true, anchor: 100n, terms } as BindingPublication;
    for (const buy of [false, true])
      for (let start = 0; start < 7; start++)
        for (let n = 1; n <= 7 - start; n++) {
          let expected = 0n;
          for (let j = start; j < start + n; j++)
            expected +=
              100n + (buy ? 1n : -1n) * BigInt(j < 3 ? 1 + j : 4 + 2 * (j - 3));
          expect(bindingQuote(p, buy, 0n, BigInt(start), BigInt(n))).toBe(
            expected,
          );
        }
    expect(bindingQuote(p, true, -8n, 0n, 1n)).toBeNull();
  });
});
