import { expect, it } from "vitest";
import {
  blockhash,
  getProgramDerivedAddress,
  getU32Encoder,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as c from "@rivalt/sdk/v03";
import {
  assertFundingCursorWire,
  fundingCursorValue,
} from "./v03-funding-original.js";
it("requires the signed market, accumulator and epoch to agree with the expiry witness", async () => {
  const payer = await Keypair.fromSeed(new Uint8Array(32).fill(63)),
    id = 7;
  const pda = (seed: string) =>
    getProgramDerivedAddress({
      programAddress: c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds: [seed, getU32Encoder().encode(id)],
    });
  const [[market], [accumulator, bump]] = await Promise.all([
    pda("market"),
    pda("fund_acc"),
  ]);
  const authority = {
    kind: "v03FundingCursor" as const,
    market: id,
    account: accumulator,
    value: String((3n << 64n) + 7n),
  };
  const ix = c.getFinalizeFundingInstruction({
    domain: payer.address,
    market,
    risk: payer.address,
    funding: payer.address,
    accumulator,
    epoch: 3n,
  });
  const { transaction } = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: blockhash("11111111111111111111111111111111"),
          lastValidBlockHeight: 100n,
        };
      },
    },
    payer,
    [ix],
    { computeUnitLimit: 80000, loadedAccountsDataSizeLimit: 4 * 1024 * 1024 },
  );
  await expect(
    assertFundingCursorWire(transaction, authority, false),
  ).resolves.toBeUndefined();
  for (const changed of [
    { market: 8 },
    { account: market },
    { value: String(2n << 64n) },
  ])
    await expect(
      assertFundingCursorWire(transaction, { ...authority, ...changed }, false),
    ).rejects.toThrow(/cursor/);
  await expect(
    assertFundingCursorWire(transaction, authority, true),
  ).rejects.toThrow(/kind/);
  const head: c.FundingAccumulatorArgs = {
    version: 2,
    bump,
    market,
    epoch: 3n,
    sequence: 7n,
    acceptedAt: 0n,
    lastRate: 0n,
    integral: 0n,
    coverage: 0,
    observedSlot: 0n,
    observedTime: 0n,
    lastDigest: new Uint8Array(32),
  };
  const encode = (x: typeof head) =>
    Buffer.from(c.getFundingAccumulatorEncoder().encode(x));
  expect(await fundingCursorValue(authority, encode(head))).toBe(
    BigInt(authority.value),
  );
  expect(
    await fundingCursorValue(
      authority,
      encode({ ...head, epoch: 4n, sequence: 0n }),
    ),
  ).toBeGreaterThan(BigInt(authority.value));
  const fresh = encode({ ...head, version: 3 });
  expect(await fundingCursorValue({ ...authority, schema: 3 }, fresh)).toBe(
    BigInt(authority.value),
  );
  await expect(
    fundingCursorValue({ ...authority, schema: 3 }, encode(head)),
  ).rejects.toThrow();
  await expect(fundingCursorValue(authority, fresh)).rejects.toThrow();
  for (const payload of [
    encode({ ...head, version: 1 }),
    encode({ ...head, bump: bump ^ 1 }),
    encode({ ...head, market: payer.address }),
    encode(head).subarray(1),
  ])
    await expect(fundingCursorValue(authority, payload)).rejects.toThrow();
});
