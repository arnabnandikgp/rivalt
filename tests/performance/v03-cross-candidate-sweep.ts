/** Native L11 candidate discovery. Timings cover CPU work on deterministic in-memory portfolios. */
import assert from "node:assert/strict";
import { performance } from "node:perf_hooks";
import { address } from "@solana/kit";
import {
  CrossCandidateIndex,
  type CrossMargin,
  type CrossSnapshot,
} from "../../packages/indexer/src/v03-cross-candidates.js";

const domain = address("11111111111111111111111111111111"),
  unit = 10n ** 12n;
const snapshot = (
  id: number,
  price: bigint,
  sequence: number,
  pending = false,
): CrossSnapshot => ({
  marketRevision: 1n,
  risk: {
    domain,
    version: 6,
    marketId: id,
    price: price * 1000000n,
    maintenanceBps: 500,
    fundingIndex: 0n,
    riskPolicyVersion: pending ? 2n : 1n,
    defaultEpoch: pending ? 1n : 0n,
    settlementStatus: pending ? 1 : 0,
    sequence: BigInt(sequence),
    configRevision: 1n,
  },
});
const leg = (market: number, q: bigint, claim: bigint) => ({
  market,
  q,
  basis: q * 100n * unit,
  trading: claim * unit,
  funding: 0n,
  checkpoint: 0n,
  reservations: 0n,
  generation: 1n,
});
function sweep(count: number) {
  const index = new CrossCandidateIndex();
  const portfolios = Array.from({ length: count }, (_, i): CrossMargin => ({
    version: 6,
    mode: 1,
    closed: 0,
    domain,
    cash: BigInt(10 + (i % 149)),
    sequence: 1n,
    slots: [
      leg(0, BigInt(1 + (i % 4)), 0n),
      leg(1, i % 7 === 0 ? 0n : -BigInt(1 + (i % 3)), i % 7 === 0 ? -3n : 0n),
    ],
  }));
  const out = [];
  for (const [step, [btc, eth, restricted]] of (
    [
      [100n, 100n, false],
      [85n, 90n, false],
      [85n, 110n, false],
      [85n, 110n, true],
    ] as const
  ).entries()) {
    let breaches = 0,
      falsePositives = 0,
      reviews = 0,
      flats = 0,
      unexpectedMiss = 0;
    const inputs = [
      snapshot(0, btc, step + 1),
      snapshot(1, eth, step + 1, restricted),
    ];
    const fence = { slot: step + 1, blockhash: "cpu-workload-" + step };
    const started = performance.now();
    const observations = portfolios.map((ma, i) =>
      index.observe(String(i), fence, ma, inputs),
    );
    const projectionMs = performance.now() - started;
    const queryAt = performance.now(),
      candidates = new Set(index.candidates());
    const queryMs = performance.now() - queryAt;
    for (const [i, ma] of portfolios.entries()) {
      const [b, e] = ma.slots;
      const expected =
        (ma.cash * unit +
          (b.q * (btc - 100n) + e.q * (eth - 100n)) * unit +
          e.trading) *
          10000n -
        (b.q * btc - e.q * eth) * unit * 500n;
      const sample = observations[i];
      assert.equal(sample.normalSurplusBps, expected);
      if (expected <= 0n) {
        breaches++;
        if (!candidates.has(String(i))) unexpectedMiss++;
      }
      if (sample.kind === "breached-leg") {
        assert(expected > 0n);
        falsePositives++;
      }
      if (sample.kind === "policy-review") {
        reviews++;
        if (!e.q) flats++;
      }
    }
    assert.equal(unexpectedMiss, 0);
    if (restricted) {
      assert.equal(reviews, count);
      assert(flats > 0);
    }
    out.push({
      step,
      count,
      projectionMs,
      queryMs,
      candidates: candidates.size,
      breaches,
      falsePositives,
      reviews,
      flats,
      unexpectedMiss,
    });
  }
  assert(out[1].falsePositives > 0 && out[2].breaches > out[1].breaches);
  return out;
}
const sizes = process.env.RIVALT_V03_SCALING === "1" ? [1000, 10000, 100000] : [1000, 10000];
console.log(JSON.stringify(sizes.flatMap(sweep), null, 2));
