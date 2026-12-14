import {
  getPublishInstruction,
  type LiquidityShapeArgs,
} from "@rivalt/sdk/v03-maker";
import type { Address } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";

/** Flat two-sided depth with a whole-atom anchor. Clearing still checks the funded lane. */
export function flatBook(depth: bigint): LiquidityShapeArgs {
  if (depth < 1n || depth > 100_000_000n)
    throw RangeError("Invalid maker depth");
  const levels = Array.from({ length: 8 }, (_, i) => ({
    endLots: i === 0 ? depth : 0n,
    offset: 0n,
    slope: 0n,
  }));
  return {
    mode: 1,
    ttlSlots: 800,
    target: 0n,
    skewStep: 1n,
    skewTick: 0n,
    longCap: depth,
    shortCap: depth,
    bidCount: 1,
    askCount: 1,
    bids: levels,
    asks: levels,
  };
}
export * from "@rivalt/sdk/v03-maker";
export {
  getRegisterMakerInstruction,
  getOpenMakerLaneInstruction,
  getManageMakerLaneInstruction,
  getRetireMakerLaneInstruction,
  getRetireMakerInstruction,
} from "@rivalt/sdk";
export function publishFlatPrice(
  actor: Keypair,
  maker: { book: Address; price: Address; producer: Address },
  epoch: bigint,
  sequence: bigint,
  anchor: bigint,
) {
  return getPublishInstruction(
    {
      actor,
      book: maker.book,
      price: maker.price,
      expectedEpoch: epoch,
      expectedSequence: sequence,
      anchor,
    },
    { programAddress: maker.producer },
  );
}

/** One publication per funded registration lane. Shape changes and revocation require the owner. */
export {
  getEnrollBindingInstruction, getPublishBindingInstruction, getRepriceBindingInstruction,
  getRevokeBindingInstruction, getBindingPublicationDecoder,
  type FirmPublicationArgs, type BindingTermsArgs, type FirmRegionArgs,
} from "@rivalt/sdk/unified";
export {firmPublicationAddress} from "@rivalt/sdk/unified-execution";

// Construct these with the external controller PDA as owner. Execution still uses a top-level signer.
export { controllerCpiAccounts, controllerDelegation, isolatedFinancialValue, buildUnifiedMarketOrder } from "@rivalt/sdk";
export { getAdjustMakerCapitalInstructionAsync, getReleaseFlatMakerCapitalInstruction } from "@rivalt/sdk/unified";

/** Reference one-lot skew steps with increasing marginal depth impact. */
export function passiveLiquidityShape(depth: bigint) {
  // Last marginal offset is 1 + 2 * (depth - 1), capped at one million.
  if (depth > 500_000n) throw RangeError("Passive depth exceeds the marginal offset limit");
  const book = flatBook(depth);
  return {
    ...book,
    skewTick: 1n,
    skewStep: 1n,
    bids: book.bids.map((r, i) =>
      i === 0 ? { ...r, offset: 1n, slope: 2n } : r,
    ),
    asks: book.asks.map((r, i) =>
      i === 0 ? { ...r, offset: 1n, slope: 2n } : r,
    ),
  };
}
