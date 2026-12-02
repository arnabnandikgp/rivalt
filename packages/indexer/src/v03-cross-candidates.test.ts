import { describe, it, expect } from "vitest";
import { address } from "@solana/kit";
import {
  CrossCandidateIndex,
  crossPolicyValuation,
  type CrossMargin,
  type CrossRisk,
} from "./v03-cross-candidates.js";
const domain = address("11111111111111111111111111111111"),
  unit = 10n ** 12n;
const leg = (market: number, q: bigint, entry: bigint, trading = 0n) => ({
  market,
  q,
  basis: q * entry * unit,
  trading: trading * unit,
  checkpoint: 0n,
  funding: 0n,
  generation: 1n,
  reservations: 0n,
});
const margin = (
  cash: bigint,
  slots: CrossMargin["slots"],
  sequence = 1n,
): CrossMargin => ({
  cash,
  slots,
  sequence,
  domain,
  version: 2,
  mode: 1,
  closed: 0,
});
const entry = (
  marketId: number,
  price: bigint,
  sequence = 1n,
  settlementStatus = 0,
  policy = 1n,
) => ({
  marketRevision: 1n,
  risk: {
    domain,
    version: 2,
    marketId,
    price: price * 1000000n,
    maintenanceBps: 500,
    fundingIndex: 0n,
    settlementStatus,
    riskPolicyVersion: policy,
    defaultEpoch: 1n,
    sequence,
    configRevision: 1n,
  } satisfies CrossRisk,
});
const fence = (slot: number) => ({ slot, blockhash: "final" + slot });
describe("cross discovery at a finalized bank", () => {
  it("retains a hedged virtual breach and reevaluates it on an ETH update", () => {
    const x = new CrossCandidateIndex(),
      ma = margin(30n, [leg(0, 1n, 100n), leg(1, -1n, 100n)]);
    const check = (n: number, btc: bigint, eth: bigint) =>
      x.observe("p", fence(n), ma, [
        entry(0, btc, BigInt(n)),
        entry(1, eth, BigInt(n)),
      ]);
    expect(check(1, 100n, 100n).kind).toBe("clear");
    expect(check(2, 85n, 90n).kind).toBe("breached-leg");
    expect(x.affected(1)).toEqual(["p"]);
    expect(x.candidates()).toEqual(["p"]);
    expect(check(3, 85n, 110n).kind).toBe("exact-breach");
    expect(check(4, 100n, 100n).kind).toBe("clear");
  });
  it("invalidates flat claim dependencies and refuses stale or incomplete input atomically", () => {
    const x = new CrossCandidateIndex(),
      ma = margin(20n, [leg(0, 1n, 100n), leg(1, 0n, 0n, -3n)]);
    const a = entry(0, 100n),
      b = entry(1, 100n),
      restricted = entry(1, 100n, 2n, 1, 2n);
    const result = x.observe("p", fence(1), ma, [a, b]);
    expect([...result.allocations.values()]).toEqual([17n * unit * 10000n]);
    expect(x.observe("p", fence(2), ma, [a, restricted]).kind).toBe(
      "policy-review",
    );
    expect(() => x.observe("p", fence(3), ma, [a])).toThrow(/Missing/);
    expect(() => x.observe("p", fence(3), ma, [a, b])).toThrow(/Stale/);
    expect(x.candidates()).toEqual(["p"]);
    expect(x.affected(1)).toEqual(["p"]);
    const settled = margin(17n, [leg(0, 1n, 100n), leg(1, 0n, 0n)], 2n);
    expect(x.observe("p", fence(4), settled, [a, restricted]).kind).toBe(
      "clear",
    );
    expect(x.affected(1)).toEqual([]);
  });
  it("reconciles signed allocations and finds every exact breach in a deterministic price grid", () => {
    let breached = 0,
      healthy = 0,
      falsePositive = 0;
    for (const cash of [3n, 17n, 80n]) {
      const ma = margin(cash, [
        leg(0, 3n, 99n, -1n),
        leg(1, -2n, 101n, 1n),
        leg(2, 0n, 0n, -3n),
      ]);
      const book = new CrossCandidateIndex();
      book.observe("p", fence(1), ma, [
        entry(0, 100n),
        entry(1, 100n),
        entry(2, 100n),
      ]);
      let n = 1;
      for (let btc = 47n; btc <= 169n; btc += 4n)
        for (let eth = 51n; eth <= 175n; eth += 3n) {
          n++;
          const markets = [
            entry(0, btc, BigInt(n)),
            entry(1, eth, BigInt(n)),
            entry(2, 100n),
          ];
          const a = book.observe("p", fence(n), ma, markets);
          const rebuilt = new CrossCandidateIndex().observe(
            "p",
            fence(n),
            ma,
            markets,
          );
          expect(rebuilt.dependencies).toEqual(a.dependencies);
          const exact =
            ((cash - 3n + 3n * (btc - 99n) - 2n * (eth - 101n)) * 10000n -
              (3n * btc + 2n * eth) * 500n) *
            unit;
          expect(a.normalSurplusBps).toBe(exact);
          expect(rebuilt.normalSurplusBps).toBe(exact);
          expect(rebuilt.kind === "exact-breach").toBe(exact <= 0n);
          expect(
            [...a.allocations.values()].reduce((total, v) => total + v, 0n),
          ).toBe((cash - 3n) * 10000n * unit);
          if (exact <= 0n) {
            breached++;
            expect(a.kind).toBe("exact-breach");
            expect(a.hints.length).toBeGreaterThan(0);
          } else {
            healthy++;
            if (a.kind === "breached-leg") falsePositive++;
          }
        }
    }
    expect(Math.min(breached, healthy, falsePositive)).toBeGreaterThan(0);
  });
  it("preserves independent reverse links on closure and rejects conflicting reuse", () => {
    const x = new CrossCandidateIndex(),
      m = margin(1n, [leg(0, 0n, 0n, -1n)]),
      a = entry(0, 100n);
    const first = x.observe("a", fence(1), m, [a]);
    first.dependencies.length = 0;
    x.observe("b", fence(1), m, [a]);
    expect(x.affected(0)).toEqual(["a", "b"]);
    expect(() => x.observe("a", fence(2), { ...m, cash: 10n }, [a])).toThrow(
      /revision/,
    );
    x.observe("a", fence(2), { ...margin(0n, [], 2n), closed: 1 }, []);
    expect(x.affected(0)).toEqual(["b"]);
    expect(x.candidates()).toEqual(["b"]);
    expect(() => x.observe("a", fence(3), margin(1n, [], 3n), [])).toThrow(
      /identity/,
    );
  });
});

it("values the restricted gain at the scenario rate and debits whole-account reserves once", () => {
  const cross = {
    ...margin(42n, [leg(0, 1n, 250n), leg(1, 1n, 150n)]),
    reserved: 2n,
  };
  const markets = [entry(0, 200n), entry(1, 200n, 2n, 2, 3n)];
  const result = crossPolicyValuation(cross, markets, 6000n);
  expect(result).toEqual({
    normalSurplusBps: 22n * unit * 10000n,
    scenarioSurplusBps: 2n * unit * 10000n,
    admission: -10n * unit,
  });
  expect(() => crossPolicyValuation(cross, markets, 10001n)).toThrow();
});
