import { getProgramDerivedAddress, getU32Encoder } from "@solana/kit";
import type { VersionedTransaction } from "@solana/web3.js";
import * as v03 from "@rivalt/sdk/v03";
export type FundingCursorAuthority = {
  kind: "v03FundingCursor";
  schema?: 2 | 3 | 4 | 5 | 6 | 7;
  market: number;
  account: string;
  value: string;
};
export async function fundingCursorValue(
  authority: FundingCursorAuthority,
  bytes: Buffer,
) {
  const id = getU32Encoder().encode(authority.market);
  const pda = (seed: string) =>
    getProgramDerivedAddress({
      programAddress: v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds: [seed, id],
    });
  const [[accumulator, bump], [market]] = await Promise.all([
    pda("fund_acc"),
    pda("market"),
  ]);
  if (
    bytes.length !== v03.getFundingAccumulatorSize() ||
    !bytes
      .subarray(0, 8)
      .equals(Buffer.from(v03.FUNDING_ACCUMULATOR_DISCRIMINATOR)) ||
    authority.account !== accumulator
  )
    throw new Error("Invalid funding cursor account");
  const state = v03.getFundingAccumulatorDecoder().decode(bytes);
  if (
    ![2,3,4,5,6,7].includes(state.version) ||
    state.version !== (authority.schema ?? 2) ||
    state.bump !== bump ||
    state.market !== market
  )
    throw new Error("Invalid funding cursor binding");
  return (state.epoch << 64n) | state.sequence;
}

export async function assertFundingCursorWire(
  tx: VersionedTransaction,
  authority: FundingCursorAuthority,
  hasInputs: boolean,
) {
  const keys = tx.message.staticAccountKeys;
  const economic = tx.message.compiledInstructions.filter(
    (ix) =>
      keys[ix.programIdIndex].address !==
      "ComputeBudget111111111111111111111111111111",
  );
  if (
    economic.length !== 1 ||
    keys[economic[0].programIdIndex].address !==
      v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS
  )
    throw new Error("Invalid funding original");
  const raw = economic[0];
  const ix = {
    programAddress: v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    data: raw.data,
    accounts: Array.from(raw.accountKeyIndexes, (i) => ({
      address: keys[i].address,
      role: 0 as const,
    })),
  };
  const sample = Buffer.from(raw.data.subarray(0, 8)).equals(
    Buffer.from(v03.SAMPLE_PREMIUM_DISCRIMINATOR),
  );
  if (
    hasInputs !== sample ||
    (!sample &&
      !Buffer.from(raw.data.subarray(0, 8)).equals(
        Buffer.from(v03.FINALIZE_FUNDING_DISCRIMINATOR),
      ))
  )
    throw new Error("Unexpected funding original kind");
  const parsed = sample
    ? v03.parseSamplePremiumInstruction(ix)
    : v03.parseFinalizeFundingInstruction(ix);
  const cursor = BigInt(authority.value);
  const id = getU32Encoder().encode(authority.market);
  const [[market], [accumulator]] = await Promise.all(
    ["market", "fund_acc"].map((seed) =>
      getProgramDerivedAddress({
        programAddress: ix.programAddress,
        seeds: [seed, id],
      }),
    ),
  );
  if (
    parsed.accounts.market.address !== market ||
    authority.account !== accumulator ||
    parsed.accounts.accumulator.address !== accumulator ||
    parsed.data.epoch !== cursor >> 64n ||
    ("sequence" in parsed.data &&
      parsed.data.sequence !== (cursor & ((1n << 64n) - 1n)))
  )
    throw new Error("Signed funding cursor differs from its expiry witness");
}
