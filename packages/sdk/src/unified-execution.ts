import {
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
} from "@solana/kit";
import * as u from "./generatedUnified/index.js";
import { withRouteCoverage, type V03RouteCoverage } from "./v03-execution.js";

const encodeAddress = getAddressEncoder();
const programAddress = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const encoder = new TextEncoder();
export async function feeCounterAddress(market: Address, shard: number) {
  if (!Number.isInteger(shard) || shard < 0 || shard >= 4)
    throw RangeError("Invalid fee counter");
  return (
    await getProgramDerivedAddress({
      programAddress,
      seeds: [
        encoder.encode("fee_counter"),
        encodeAddress.encode(market),
        Uint8Array.of(shard),
      ],
    })
  )[0];
}
export async function marketFeeCounters(market: Address) {
  return Promise.all([0, 1, 2, 3].map((i) => feeCounterAddress(market, i)));
}
export async function firmPublicationAddress(lane: Address) {
  return (
    await getProgramDerivedAddress({
      programAddress,
      seeds: [encoder.encode("firm"), encodeAddress.encode(lane)],
    })
  )[0];
}
export const executionPolicyLabel = {
  explicit: "Exact maker split",
  best: "Best among nominated canonical makers",
  bestOfMenu: "Best of these signed allocations",
} as const;
type OrderAccounts = Omit<
  u.ExecuteBestInput,
  "feeCounter" | "margin" | "market" | "readonlyWitnesses" | "writableWitnesses"
> & { margin: Address; market: Address };
type Policy =
  | { kind: "best" | "explicit" }
  | { kind: "makerUnwind"; registration: Address; lane: Address }
  | {
      kind: "bestOfMenu";
      grossLimit: bigint;
      generations: bigint[];
      vectors: bigint[][];
    };
function unsigned(value: bigint | number): bigint {
  if (typeof value === "number" && !Number.isSafeInteger(value))
    throw RangeError("Unsafe integer in signed order");
  const n = BigInt(value);
  if (n < 0n || n > (1n << 64n) - 1n)
    throw RangeError("Order field exceeds u64");
  return n;
}
export async function buildUnifiedMarketOrder(
  policy: Policy,
  input: OrderAccounts,
  coverage: V03RouteCoverage,
): Promise<Instruction> {
  const { intent } = input,
    candidates = intent.candidates,
    n = candidates.length;
  if (
    intent.schema !== 7 ||
    intent.signatureVersion !== 7 ||
    intent.genesis.length !== 32 ||
    n < 1 ||
    n > 3 ||
    n !== coverage.nominees.length ||
    candidates.some(
      (c, i) =>
        c.id !== coverage.nominees[i].id ||
        (i > 0 && c.id <= candidates[i - 1].id),
    )
  )
    throw RangeError("Invalid unified signing domain or nominee set");
  const quantity = unsigned(intent.quantity);
  if (quantity === 0n) throw RangeError("Empty signed quantity");
  for (const amount of [
    intent.allIn,
    intent.maxFee,
    intent.expectedMarginSequence,
    intent.expectedSequence,
    intent.expectedGeneration,
    intent.nonce,
    intent.expirySlot,
  ])
    unsigned(amount);
  const exact = candidates.map((c) => unsigned(c.exactLots));
  const valid = (v: bigint[]) =>
    v.length === 3 &&
    v.slice(n).every((x) => x === 0n) &&
    v.filter((x) => x > 0n).length <= 2 &&
    v.reduce((s, q) => s + unsigned(q), 0n) === quantity;
  if (
    policy.kind === "explicit" || policy.kind === "makerUnwind"
      ? !valid([...exact, ...Array<bigint>(3 - n).fill(0n)])
      : exact.some((q) => q !== 0n)
  )
    throw RangeError("Invalid signed maker split");
  const financial = coverage.traderPosition ?? input.margin;
  const feeCounter = await feeCounterAddress(
    input.market,
    encodeAddress.encode(financial)[0] % 4,
  );
  const args = { ...input, feeCounter };
  let base: Instruction;
  if (policy.kind === "bestOfMenu") {
    if (
      policy.generations.length !== n ||
      policy.vectors.length === 0 ||
      policy.vectors.length > 16 ||
      policy.vectors.some((v) => !valid(v)) ||
      new Set(policy.vectors.map((v) => v.join(","))).size !==
        policy.vectors.length
    )
      throw RangeError("Invalid signed allocation menu");
    for (const [i, g] of policy.generations.entries()) {
      const nominee = coverage.nominees[i];
      if (
        unsigned(g) > 0n
          ? nominee.firmPublication !==
            (await firmPublicationAddress(nominee.lane))
          : nominee.firmPublication !== undefined
      )
        throw RangeError("Publication does not match its signed lane");
    }
    base = u.getExecuteBestOfMenuInstruction({
      ...args,
      grossLimit: unsigned(policy.grossLimit),
      generations: policy.generations,
      vectors: policy.vectors,
    });
  } else {
    if (coverage.nominees.some((m) => m.firmPublication !== undefined))
      throw RangeError("Canonical execution requires canonical publications");
    if (policy.kind === "makerUnwind") {
      if (!coverage.traderPosition)
        throw RangeError("Maker unwind requires the initiating lane position");
      return withRouteCoverage(
        u.getUnwindMakerInstruction(args),
        coverage,
        undefined,
        [policy.registration, policy.lane],
      );
    }
    base =
      policy.kind === "explicit"
        ? u.getExecuteRouteInstruction(args)
        : u.getExecuteBestInstruction(args);
  }
  return withRouteCoverage(base, coverage);
}

/** Spending authenticates all four counters in clearing. The client derives the canonical set. */
export async function buildUnifiedSweep(
  input: Omit<
    u.SweepFeesInput,
    "market" | "writableWitnesses" | "readonlyWitnesses"
  > & { market: Address },
) {
  return u.getSweepFeesInstruction({
    ...input,
    writableWitnesses: await marketFeeCounters(input.market),
  });
}
export async function buildUnifiedActivation(
  input: Omit<
    u.ActivateLocalMarketInput,
    "market" | "writableWitnesses" | "readonlyWitnesses"
  > & { market: Address },
) {
  return u.getActivateLocalMarketInstruction({
    ...input,
    readonlyWitnesses: await marketFeeCounters(input.market),
  });
}

/** Individual order PDA for cross or draining legacy isolated orders.
 * For new isolated orders use buildPackedExecution from @rivalt/sdk/packed-orders. */
export async function buildUnifiedRestingExecution(
  input: Omit<
    u.ExecuteRestingOrderInput,
    "feeCounter" | "margin" | "market"
  > & { margin: Address; market: Address },
  order: Address,
  coverage: V03RouteCoverage,
) {
  if (coverage.nominees.some((m) => m.firmPublication !== undefined))
    throw RangeError("Durable execution uses the placed canonical terms");
  const feeCounter = await feeCounterAddress(
    input.market,
    encodeAddress.encode(coverage.traderPosition ?? input.margin)[0] % 4,
  );
  return withRouteCoverage(
    u.getExecuteRestingOrderInstruction({ ...input, feeCounter }),
    coverage,
    order,
  );
}
