/** Deterministic cross portfolios. The signed target is market 19 so
 * the selected slot can occur at every ordinal, including after 15 siblings.
 */
import { getProgramDerivedAddress, type Address } from "@solana/kit";
import * as c from "@rivalt/sdk/unified";

export const targetMarket = 19;
const unit = 10n ** 12n;
const tick = 10n ** 6n;
const control = [
  "capacity",
  "capacity missing risk",
  "capacity stale",
  "missing state",
  "missing risk",
  "stale",
  "restricted sibling",
  "restricted reduction",
  "restricted clear",
  "restricted claim",
  "restricted hold",
  "restricted order",
  "fee short",
  "extra witness",
  "sibling loss",
  "credit",
  "fractional margin",
  "aggregate boundary",
];
export const marketCases = [
  ...Array.from({ length: 16 }, (_, i) => [
    "insert " + i,
    "existing " + i,
  ]).flat(),
  ...Array.from({ length: 14 }, (_, i) => "width " + (i + 2)),
  ...control,
];

export async function marketFixture(
  label: string,
  domain: Address,
  source: Address,
  now: bigint,
) {
  const pda = (...seeds: (string | Uint8Array)[]) =>
    getProgramDerivedAddress({
      programAddress: c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds,
    });
  const full = label.startsWith("insert ") || label.startsWith("existing ");
  const inserting = label.startsWith("insert ") || label.startsWith("capacity");
  const count = label.startsWith("capacity")
    ? 17
    : full
      ? 16
      : label.startsWith("width ")
        ? Number(label.slice(6))
        : 3;
  const index = full ? Number(label.split(" ")[1]) : Math.floor(count / 2);
  const slots: c.SlotArgs[] = [];
  const inputs = new Map<Address, Uint8Array>();
  const witnesses: Address[] = [];
  let held = 0n;
  for (let i = 0; i < count; i++) {
    const id = targetMarket + i - index;
    if (id === targetMarket && inserting) continue;
    const q = i % 2 ? -2n : 1n;
    const mark =
      id === targetMarket ? 100n * tick : (90n + BigInt(i)) * tick + 1n;
    const restricted = i === 0 && label.startsWith("restricted ");
    const empty =
      restricted &&
      !["restricted sibling", "restricted reduction"].includes(label);
    const reservations = i === 0 && label === "restricted hold" ? 11n : 0n;
    held += reservations;
    slots.push({
      market: id,
      q: empty ? 0n : q,
      basis: empty ? 0n : q * mark * tick,
      trading:
        i === 0 && label === "restricted claim"
          ? 1n
          : i === 0 && label === "sibling loss"
            ? -1000n * unit
            : i === 0 && label === "credit"
              ? 1000n * unit
              : 0n,
      funding: empty ? 0n : BigInt(i - 1),
      checkpoint: empty ? 0n : q * BigInt(i),
      generation: 1n,
      reservations,
      openOrders:
        reservations || (i === 0 && label === "restricted order") ? 1 : 0,
    });
    if (id === targetMarket) continue;
    const bytes = Uint8Array.of(id, 0, 0, 0);
    const [market] = await pda("market", bytes);
    const [state, sb] = await pda("mstate", bytes);
    const [risk, rb] = await pda("risk_snap", Uint8Array.of(0, 0), bytes);
    if (i !== 0 || label !== "missing state") witnesses.push(state);
    if (i !== 0 || !label.endsWith("missing risk")) witnesses.push(risk);
    inputs.set(
      state,
      Uint8Array.from(
        c
          .getMarketStateEncoder()
          .encode({ version: 7, bump: sb, market, revision: 5n, status: 2 }),
      ),
    );
    inputs.set(
      risk,
      Uint8Array.from(
        c.getMarketRiskEntryEncoder().encode({
          version: 7,
          bump: rb,
          profile: 1,
          domain,
          market,
          marketId: id,
          source,
          sourceSequence: 3n,
          publishSlot: i === 0 && label.endsWith("stale") ? now - 4001n : now,
          publishTime: now,
          price: mark,
          confidence: 0n,
          confidenceBps: 1,
          configRevision: 5n,
          initialBps: 1000,
          maintenanceBps: 500,
          fundingIndex: BigInt(i),
          fundingEpoch: 1n,
          nextFundingTime: now + 3600n,
          settlementStatus: restricted ? 1 : 0,
          riskPolicyVersion: 1n,
          defaultEpoch: restricted ? 1n : 0n,
          sequence: 4n,
          crossHolds: 0,
          isolatedDefault: false,
        }),
      ),
    );
  }
  if (index % 2) witnesses.reverse();
  const cash =
    label === "fee short"
      ? 11n
      : label === "credit"
        ? 11n
        : label === "aggregate boundary"
          ? 50n
          : label === "fractional margin"
            ? 51n
            : 1000n;
  return { inputs, slots, held, cash, witnesses };
}
