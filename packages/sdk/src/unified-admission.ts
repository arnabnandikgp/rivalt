/** Snapshot preview, in schema-7 internal quote units. Only the clearing planner commits. */
const scale = 1_000_000_000_000n;
const quantum = 1_000_000n;
const bps = 10_000n;
const maxLots = 100_000_000n;
const maxPrice = 10n ** 21n;
const maxCash = 10n ** 15n;
const maxCoefficient = 10n ** 32n;
const abs = (n: bigint) => (n < 0n ? -n : n);
const min = (a: bigint, b: bigint) => (a < b ? a : b);
const debt = (n: bigint) => min(n, 0n);
const credit = (n: bigint) => n - debt(n);
const floor = (n: bigint, d: bigint) => n / d - BigInt(n % d < 0n);
const ceil = (n: bigint, d: bigint) => -floor(-n, d);
type Position = {
  q: bigint;
  basis: bigint;
  trading: bigint;
  funding: bigint;
  checkpoint: bigint;
};
export type PreviewRiskRow = Position & {
  market: number;
  mark: bigint;
  index: bigint;
  maintenanceBps: number;
  initialBps: number;
  restricted: boolean;
};
type Portfolio = {
  cash: bigint;
  fraction: bigint;
  reserved: bigint;
  baseLimit: bigint;
  reduceOnly?: boolean;
  rows: readonly PreviewRiskRow[];
};
function validPosition(p: Position) {
  if (
    abs(p.q) > maxLots ||
    [p.basis, p.trading, p.funding, p.checkpoint].some(
      (c) => abs(c) > maxCoefficient,
    )
  )
    return false;
  if (!p.q) return p.basis === 0n && p.checkpoint === 0n;
  const basis = p.q > 0n ? p.basis : -p.basis;
  return (
    basis >= abs(p.q) * quantum &&
    basis <= abs(p.q) * maxPrice &&
    p.basis % quantum === 0n &&
    p.checkpoint % p.q === 0n &&
    abs(p.checkpoint) <= abs(p.q) * maxPrice
  );
}
function representableFill(p: PreviewRiskRow, delta: bigint, gross: bigint) {
  const n = abs(delta),
    sign = delta > 0n ? 1n : -1n,
    value = gross * scale;
  if (value < n * quantum || value > n * maxPrice) return false;
  const funding = p.funding + p.checkpoint - p.q * p.index;
  const q = p.q + delta,
    signed = sign * value;
  let realized = 0n;
  if (p.q * delta < 0n) {
    const closed = min(abs(p.q), n);
    realized =
      (floor(-signed * closed, n * quantum) -
        ceil(p.basis * closed, abs(p.q) * quantum)) *
      quantum;
  }
  return validPosition({
    q,
    funding,
    trading: p.trading + realized,
    basis: p.basis + signed + realized,
    checkpoint: q * p.index,
  });
}
/** Supply one complete market-ID-ordered portfolio, including every flat unpaid claim. */
export function prepareUnifiedAdmission(
  p: Portfolio,
  market: number,
  stressBps = 0,
) {
  const target = p.rows.find((r) => r.market === market);
  if (
    !target ||
    p.rows.length > 16 ||
    p.cash < p.reserved ||
    p.reserved < 0n ||
    p.fraction < 0n ||
    p.fraction >= scale ||
    p.cash * scale + p.fraction > maxCash * scale ||
    p.baseLimit < 0n ||
    !Number.isInteger(stressBps) ||
    stressBps < 0 ||
    stressBps > 10_000
  )
    throw RangeError("Invalid financial preview");
  let equity = p.cash * scale + p.fraction,
    eligible = equity - p.reserved * scale;
  let initial = 0n,
    maintenance = 0n,
    withheld = 0n,
    targetClaim = 0n,
    restricted = false;
  for (const [i, r] of p.rows.entries()) {
    if (
      !validPosition(r) ||
      r.mark < quantum ||
      r.mark > maxPrice ||
      r.mark % quantum ||
      abs(r.index) > maxPrice ||
      !Number.isInteger(r.market) ||
      r.market < 0 ||
      r.market > 0xffffffff ||
      (i && r.market <= p.rows[i - 1].market) ||
      !Number.isInteger(r.initialBps) ||
      !Number.isInteger(r.maintenanceBps) ||
      r.maintenanceBps < 0 ||
      r.maintenanceBps >= 10000 ||
      r.initialBps < r.maintenanceBps ||
      r.initialBps > 10000
    )
      throw RangeError("Invalid financial row");
    const claim =
      r.q * r.mark -
      r.basis +
      r.trading +
      r.funding +
      r.checkpoint -
      r.q * r.index;
    equity += claim;
    eligible += debt(claim);
    initial += abs(r.q) * r.mark * BigInt(r.initialBps);
    maintenance += abs(r.q) * r.mark * BigInt(r.maintenanceBps);
    if (r.restricted) {
      restricted = true;
      withheld += credit(claim);
    }
    if (r.market === market) targetClaim = claim;
  }
  return (delta: bigint, gross: bigint, fee: bigint) => {
    const q = target.q + delta;
    if (
      !delta ||
      abs(delta) > 2n * maxLots ||
      abs(q) > p.baseLimit ||
      gross <= 0n ||
      gross > maxCash ||
      fee < 0n ||
      p.cash - fee < p.reserved ||
      !representableFill(target, delta, gross)
    )
      return false;
    const reduces = q * target.q >= 0n && abs(q) < abs(target.q);
    if ((restricted || p.reduceOnly) && !reduces) return false;
    const change = delta * target.mark - (delta > 0n ? gross : -gross) * scale;
    const claim = targetClaim + change,
      after = equity + change - fee * scale;
    const usable = eligible + debt(claim) - debt(targetClaim) - fee * scale;
    const exposureChange = (abs(q) - abs(target.q)) * target.mark;
    const im = ceil(
      initial + exposureChange * BigInt(target.initialBps),
      bps * scale,
    );
    const stress = reduces
      ? 0n
      : ceil(abs(q) * target.mark * BigInt(stressBps), bps * scale);
    if (usable >= (im + stress) * scale) return true;
    const surplus = equity * bps - maintenance;
    const next =
      after * bps -
      maintenance -
      exposureChange * BigInt(target.maintenanceBps);
    if (
      !reduces ||
      next < surplus ||
      debt(after) < debt(equity) ||
      debt(usable) < debt(eligible)
    )
      return false;
    const locked =
      withheld + (target.restricted ? credit(claim) - credit(targetClaim) : 0n);
    return (
      !restricted ||
      (next - locked * bps >= surplus - withheld * bps &&
        debt(after - locked) >= debt(equity - withheld))
    );
  };
}
