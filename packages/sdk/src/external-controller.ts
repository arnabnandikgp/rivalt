import {
  address,
  AccountRole,
  type Address,
  type AccountMeta,
  type Instruction,
  getAddressEncoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
} from "@solana/kit";
import {
  getSetDelegateInstruction,
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing,
  type Isolated,
  type MarketRiskEntry,
  type SetDelegateInput,
} from "./generatedUnified/index.js";

const none = address("11111111111111111111111111111111");

/** Schema 7 has one expiring delegate per root. Replacing or revoking advances its sequence. */
export function controllerDelegation(
  input: Pick<SetDelegateInput, "owner" | "margin">,
  grant: {
    account: "trader" | "maker";
    delegate: Address;
    expiry: bigint;
    trading?: boolean;
    claims?: boolean;
    makerUnwind?: boolean;
  } | null,
) {
  if (!grant)
    return getSetDelegateInstruction({
      ...input,
      key: none,
      expiry: 0n,
      flags: 0,
    });
  if (
    grant.delegate === none ||
    grant.expiry <= 0n ||
    grant.expiry >= 1n << 63n ||
    (grant.trading && grant.account !== "trader") ||
    (grant.makerUnwind && grant.account !== "maker")
  )
    throw RangeError("Invalid margin delegation");
  const flags =
    (grant.trading ? 1 : 0) |
    (grant.claims ? 4 : 0) |
    (grant.makerUnwind ? 8 : 0);
  if (!flags) throw RangeError("Empty grant; pass null to revoke");
  return getSetDelegateInstruction({
    ...input,
    key: grant.delegate,
    expiry: grant.expiry,
    flags,
  });
}

/** Outer metas for an application wrapping one generated CPI. The caller supplies its own
 * instruction encoding and policy. Only the specified PDA signs inside invoke_signed. */
export function controllerCpiAccounts(
  owner: Address,
  instruction: Instruction,
): readonly AccountMeta[] {
  const inputs = instruction.accounts ?? [];
  if (!inputs.some((a) => a.address === owner && (a.role & 2) !== 0))
    throw Error(
      "Inner instruction does not require the controller PDA signature",
    );
  return [
    { address: instruction.programAddress, role: AccountRole.READONLY },
    ...inputs.map((a) =>
      a.address === owner
        ? { address: owner, role: (a.role & 1) as AccountRole }
        : a,
    ),
  ];
}

export async function controllerTraderAddresses(
  owner: Address,
  rootId: number,
  marketId: number,
  subId = 0,
) {
  for (const [n, max] of [
    [rootId, 0xffffffff],
    [marketId, 0xffffffff],
    [subId, 0xffff],
  ]) {
    if (!Number.isInteger(n) || n < 0 || n > max)
      throw RangeError("Trader address index out of range");
  }
  const word = getU32Encoder(),
    key = getAddressEncoder();
  const margin = (
    await getProgramDerivedAddress({
      programAddress: clearing,
      seeds: ["margin", key.encode(owner), word.encode(rootId)],
    })
  )[0];
  const position = (
    await getProgramDerivedAddress({
      programAddress: clearing,
      seeds: [
        "iso",
        key.encode(margin),
        word.encode(marketId),
        getU16Encoder().encode(subId),
      ],
    })
  )[0];
  const record = async (financial: Address) =>
    (
      await getProgramDerivedAddress({
        programAddress: clearing,
        seeds: ["exec", key.encode(financial)],
      })
    )[0];
  const [isolatedRecord, crossRecord] = await Promise.all([
    record(position),
    record(margin),
  ]);
  return { margin, position, isolatedRecord, crossRecord };
}

/** Face-value reporting for ONE isolated position from a coherent authenticated observation.
 * Excludes root cash, other positions, owner residuals, and pending token transfers.
 * Amounts are 10^-12 quote atoms. Clearing decides admission, payout and release. */
export function isolatedFinancialValue(
  position: Isolated,
  risk: MarketRiskEntry,
) {
  if (
    risk.version !== 7 ||
    position.version !== 7 ||
    position.core.market !== risk.marketId ||
    risk.price <= 0n
  )
    throw Error("Mismatched position and risk snapshot");
  const unit = 1_000_000_000_000n,
    leg = position.core;
  const funded = position.cash * unit + position.fundedRemainder;
  const openTrading = leg.q * risk.price * 1_000_000n - leg.basis;
  const dueFunding = leg.checkpoint - leg.q * risk.fundingIndex;
  return {
    funded,
    openTrading,
    realizedTrading: leg.trading,
    realizedFunding: leg.funding,
    dueFunding,
    reserved: leg.reservations * unit,
    markedEquity: funded + openTrading + leg.trading + leg.funding + dueFunding,
  };
}
