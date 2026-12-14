import { expect, it } from "vitest";
import { passiveLiquidityShape } from "./index.js";

it("bounds the passive shape at its last marginal offset", () => {
  const valid = passiveLiquidityShape(500_000n);
  for (const side of [valid.asks, valid.bids]) {
    const { offset, slope, endLots } = side[0];
    expect(BigInt(offset) + BigInt(slope) * (BigInt(endLots) - 1n)).toBe(
      999_999n,
    );
  }
  expect(() => passiveLiquidityShape(500_001n)).toThrow(RangeError);
  expect(() => passiveLiquidityShape(0n)).toThrow(RangeError);
});
