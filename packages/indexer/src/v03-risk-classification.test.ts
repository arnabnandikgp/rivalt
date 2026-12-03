import { describe, it, expect } from "vitest";
import { address } from "@solana/kit";
import { v03QuoteUnits } from "@rivalt/sdk/v03-preparation";
import { classifyV03PrimaryCell } from "./v03-risk-classification.js";

const domain = address("11111111111111111111111111111111");
describe("primary risk candidates", () => {
  it.each([1, 2])(
    "compares both sides and negative page endpoints exactly in schema %s",
    (version) => {
      const unit = v03QuoteUnits(version).perPriceSubatom;
      const layout = { version, domain, market: 7, tickWidth: 10n };
      for (const side of [0, 1] as const)
        for (const page of [-1n, 0n])
          for (const offset of [0, 63]) {
            const lower = (64n * page + BigInt(offset)) * 10n * unit,
              upper = lower + 10n * unit;
            // P=100 with 5% MM gives 95 or 105 before funding. Choose F to place the threshold exactly.
            for (const [x, want] of [
              [lower - 1n, side ? "safe" : "full"],
              [lower, side ? "boundary" : "full"],
              [lower + 1n, "boundary"],
              [upper - 1n, "boundary"],
              [upper, side ? "full" : "safe"],
            ] as const) {
              const risk = {
                version,
                domain,
                marketId: 7,
                configRevision: 2n,
                settlementStatus: 0,
                price: 100n,
                fundingIndex: (side ? 105n : 95n) * unit - x,
                maintenanceBps: 500,
              };
              expect(
                classifyV03PrimaryCell(layout, risk, 2n, side, page, offset),
              ).toBe(want);
              expect(
                classifyV03PrimaryCell(
                  layout,
                  { ...risk, settlementStatus: 1 },
                  2n,
                  side,
                  page,
                  offset,
                ),
              ).toBe("individual");
              expect(() =>
                classifyV03PrimaryCell(layout, risk, 1n, side, page, offset),
              ).toThrow(/Unsynchronized/);
            }
          }
    },
  );
});
