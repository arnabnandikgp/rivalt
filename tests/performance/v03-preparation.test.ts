import { createHash } from "node:crypto";
import { address } from "@solana/kit";
import { describe, it, expect } from "vitest";
import {
  getV03IsolatedDecoder,
  prepareIsolatedPages,
  isolatedPositionShard,
  type IsolatedBounds,
} from "@rivalt/sdk/v03-preparation";

import * as previous from "@rivalt/sdk/v03";
import * as exact from "@rivalt/sdk/v03-exact";

it("isolated accounts bind their discriminator, layout, schema and funded balance", () => {
  const account = {
    version: 3,
    bump: 1,
    margin: address("11111111111111111111111111111111"),
    subId: 0,
    closed: 0,
    cash: 5n,
    fundedRemainder: 600_000_000_000n,
    core: {
      market: 0,
      q: 1n,
      basis: 50_000_000_000_000n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: 1n,
      reservations: 0n,
    },
  };
  const bytes = Buffer.from(exact.getIsolatedEncoder().encode(account));
  const old = Buffer.from(
    previous.getIsolatedEncoder().encode({ ...account, version: 2 }),
  );
  expect(getV03IsolatedDecoder(3).decode(bytes).fundedRemainder).toBe(
    account.fundedRemainder,
  );
  expect(getV03IsolatedDecoder(2).decode(old).fundedRemainder).toBe(0n);
  const wrongTag = Buffer.from(bytes);
  wrongTag[0] ^= 1;
  for (const b of [
    old,
    wrongTag,
    Buffer.concat([bytes, Buffer.alloc(1)]),
    exact
      .getIsolatedEncoder()
      .encode({ ...account, fundedRemainder: 10n ** 12n }),
  ]) {
    expect(() => getV03IsolatedDecoder(3).decode(b)).toThrow();
    expect(() => exact.decodeIsolated({address: account.margin, programAddress: previous.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      executable: false, lamports: 0n, space: BigInt(b.length), data: b} as Parameters<typeof exact.decodeIsolated>[0])).toThrow();
  }
  expect(() => getV03IsolatedDecoder(2).decode(bytes)).toThrow();
});

const base: IsolatedBounds = {
  market: 1,
  shard: 0,
  width: 2n,
  position: {
    q: 2n,
    basis: 200n,
    checkpoint: 0n,
    trading: 0n,
    funding: 0n,
    cash: 0n,
  },
  delta: [-4n, 2n],
  price: [50n, 150n],
  funding: [-10n, 10n],
  feeCeiling: 0n,
};
describe("isolated execution destinations", () => {
  it("contains independent post-fill destinations on both sides of flat", () => {
    const plan = prepareIsolatedPages([base], 64);
    expect(plan.kind).toBe("prepared");
    if (plan.kind !== "prepared") throw Error();
    const found = new Set(plan.pages.map((p) => p.side + "/" + p.index));
    for (let d = -4; d <= 2; d++)
      for (let p = 50; p <= 150; p++)
        for (let f = -10; f <= 10; f++) {
          const q = 2 + d;
          if (!q) continue;
          // Economic equity at mark p before/after a fill there is identical. Solve E=q*(P-F-K).
          const equity = 2 * (p - 100 - f);
          const key = p - f - equity / q;
          expect(
            found.has((q > 0 ? "long/" : "short/") + Math.floor(key / 128)),
          ).toBe(true);
        }
  });
  it("a fine funding tick can change the authoritative destination at an exact page edge", () => {
    const item: IsolatedBounds = {
      ...base,
      width: 1n,
      position: { ...base.position, q: 0n, basis: 0n },
      delta: [1n, 1n],
      price: [64n, 64n],
      funding: [0n, 1n],
    };
    expect(prepareIsolatedPages([item], 2, 2)).toEqual({
      kind: "prepared",
      pages: [0n, 1n].map((index) => ({
        market: 1,
        shard: 0,
        side: "long",
        index,
      })),
    });
    expect(prepareIsolatedPages([item], 2, 5)).toEqual(prepareIsolatedPages([item], 2, 4));
    expect(prepareIsolatedPages([item], 2, 6)).toEqual(prepareIsolatedPages([item], 2, 5));
    expect(prepareIsolatedPages([item], 2, 7)).toEqual(prepareIsolatedPages([item], 2, 6));
    expect(() => prepareIsolatedPages([item], 2, 8)).toThrow(/schema/);
  });
  it("subtracts funded lane fractions before choosing a page", () => {
    const item: IsolatedBounds = {
      ...base,
      width: 1n,
      position: { ...base.position, q: 0n, basis: 0n, fundedRemainder: 1n },
      delta: [1n, 1n],
      price: [64n, 64n],
      funding: [0n, 0n],
    };
    expect(prepareIsolatedPages([item], 1, 3)).toEqual({
      kind: "prepared",
      pages: [{ market: 1, shard: 0, side: "long", index: 0n }],
    });
    expect(() => prepareIsolatedPages([item], 1, 2)).toThrow(RangeError);
    for (const [cash, fundedRemainder] of [
      [0n, 10n ** 12n],
      [10n ** 15n, 1n],
    ]) {
      expect(() =>
        prepareIsolatedPages(
          [{ ...item, position: { ...item.position, cash, fundedRemainder } }],
          1,
          3,
        ),
      ).toThrow(RangeError);
    }
  });
  it("counts declared old pages and deduplicates candidates sharing a page", () => {
    const item = {
      ...base,
      delta: [0n, 0n] as const,
      oldPage: { market: 1, shard: 0, side: "long" as const, index: -2n },
    };
    const result = prepareIsolatedPages([item, item], 2);
    expect(result).toEqual({
      kind: "prepared",
      pages: [item.oldPage, { market: 1, shard: 0, side: "long", index: 0n }],
    });
    expect(prepareIsolatedPages([item], 1).kind).toBe("narrow-search");
  });
  it("requires a narrower signed range near a reversal and preserves negative page floor", () => {
    const wide = {
      ...base,
      feeCeiling: 100n,
      position: { ...base.position, cash: 500n },
    };
    expect(prepareIsolatedPages([wide], 64).kind).toBe("narrow-search");
    const exact = {
      ...wide,
      delta: [-3n, -3n] as const,
      price: [100n, 100n] as const,
      funding: [0n, 0n] as const,
      feeCeiling: 0n,
    };
    expect(prepareIsolatedPages([exact], 1).kind).toBe("prepared");
    const negative = {
      ...base,
      position: { ...base.position, q: 1n, basis: 999999n, cash: 1n },
      delta: [0n, 0n] as const,
    };
    expect(prepareIsolatedPages([negative], 1)).toEqual({
      kind: "prepared",
      pages: [{ market: 1, shard: 0, side: "long", index: -1n }],
    });
  });
});

it("keeps the existing shard mapping and permits a fresh 32-shard layout", async () => {
  const position = address("11111111111111111111111111111111");
  const input = Buffer.alloc(37);
  const market = 0x01234567;
  input.writeUInt32LE(market, 32);
  for (const schema of [1, 2, 3, 4, 5]) {
    input[36] = schema;
    const hash = createHash("sha256").update(input).digest().readUInt16LE(0);
    for (const count of [1, 2, 4, 8, 16, 32]) {
      expect(await isolatedPositionShard(position, market, count, schema)).toBe(
        hash % count,
      );
    }
  }
  await expect(isolatedPositionShard(position, market, 64)).rejects.toThrow(
    RangeError,
  );
});

it("refuses maker configuration that would be truncated on the wire", () => {
  for (const makerStressBps of [200.9, NaN, -1, 10001])
    expect(() => previous.getInitializeExposureBudgetInstructionDataEncoder().encode({ maximum: 1n, makerStressBps })).toThrow();
  const encode = (id: number, bytes: number) => previous.getRegisterMakerInstructionDataEncoder().encode({id, approvedHash: new Uint8Array(bytes)});
  for (const id of [0.9, NaN, -1, 2**32]) expect(() => encode(id, 32)).toThrow();
  for (const n of [31, 33]) expect(() => encode(1, n)).toThrow();
  expect(encode(1, 32).length).toBe(44);
});
