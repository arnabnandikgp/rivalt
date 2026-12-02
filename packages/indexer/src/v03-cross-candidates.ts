import type { MarketRiskEntry, Margin, Slot } from "@rivalt/sdk/v03";
import { v03QuoteUnits } from "@rivalt/sdk/v03-preparation";
import type { BlockFence } from "./finalized-block.js";

type CrossLeg = Pick<
  Slot,
  | "market"
  | "q"
  | "basis"
  | "checkpoint"
  | "trading"
  | "funding"
  | "reservations"
  | "generation"
>;
export type CrossMargin = Pick<
  Margin,
  "version" | "mode" | "closed" | "domain" | "cash" | "sequence"
> & { slots: readonly CrossLeg[] };
export type CrossRisk = Pick<
  MarketRiskEntry,
  | "version"
  | "domain"
  | "marketId"
  | "price"
  | "maintenanceBps"
  | "fundingIndex"
  | "settlementStatus"
  | "riskPolicyVersion"
  | "defaultEpoch"
  | "sequence"
  | "configRevision"
>;
export type CrossSnapshot = { risk: CrossRisk; marketRevision: bigint };
type Certificate = {
  marginSequence: bigint;
  allocations: Map<number, bigint>;
  policy: Map<number, string>;
};
const bps = 10000n;
const occupied = (s: CrossLeg) =>
  s.q !== 0n ||
  s.trading !== 0n ||
  s.funding !== 0n ||
  s.basis !== 0n ||
  s.checkpoint !== 0n ||
  s.reservations !== 0n;
const absolute = (n: bigint) => (n < 0n ? -n : n);
const policy = (risk: CrossRisk) =>
  [
    risk.configRevision,
    risk.riskPolicyVersion,
    risk.defaultEpoch,
    risk.settlementStatus,
  ].join("/");
function values(margin: CrossMargin, inputs: readonly CrossSnapshot[]) {
  const units = v03QuoteUnits(margin.version);
  if (
    margin.mode !== 1 ||
    (margin.closed !== 0 &&
      (margin.closed !== 1 ||
        margin.cash !== 0n ||
        margin.slots.some(occupied))) ||
    margin.cash < 0n ||
    margin.slots.length > 16
  )
    throw Error("Invalid cross portfolio");
  const risks = new Map(inputs.map((s) => [s.risk.marketId, s]));
  if (
    risks.size !== inputs.length ||
    new Set(margin.slots.map((s) => s.market)).size !== margin.slots.length
  )
    throw Error("Duplicate cross dependency");
  const legs = margin.slots
    .filter(occupied)
    .map((s) => {
      const entry = risks.get(s.market);
      if (!entry) throw Error("Missing cross dependency");
      const { risk, marketRevision } = entry;
      if (
        risk.domain !== margin.domain ||
        risk.version !== margin.version ||
        risk.sequence <= 0n ||
        risk.configRevision !== marketRevision ||
        marketRevision <= 0n ||
        risk.price <= 0n ||
        risk.maintenanceBps < 0 ||
        risk.maintenanceBps >= 10000
      )
        throw Error("Invalid cross risk snapshot");
      if (s.q === 0n && (s.basis !== 0n || s.checkpoint !== 0n))
        throw Error("Noncanonical flat leg");
      const price = risk.price * units.perPriceSubatom,
        open = s.q * (price - risk.fundingIndex) - s.basis + s.checkpoint;
      const claim = open + s.trading + s.funding,
        maintenance = absolute(s.q) * price * BigInt(risk.maintenanceBps);
      return {
        market: s.market,
        active: s.q !== 0n,
        realized: s.trading + s.funding,
        claim,
        individual: open * bps - maintenance,
        maintenance,
        risk,
      };
    })
    .sort((a, b) => a.market - b.market);
  const cash = margin.cash * units.perAtom;
  const effective = legs.reduce((n, l) => n + l.realized, cash) * bps;
  const normal = legs.reduce(
    (n, l) => n + l.claim * bps - l.maintenance,
    cash * bps,
  );
  return { cash, legs, effective, normal };
}
/** Read-only sensitivity to a common recovery rate for markets with outstanding defaults.
 * Negative claims always enter in full. Recovery rates never authorize payment or liquidation. */
export function crossPolicyValuation(
  margin: CrossMargin & Pick<Margin, "reserved">,
  snapshots: readonly CrossSnapshot[],
  recoveryBps: bigint,
) {
  if (recoveryBps < 0n || recoveryBps > bps)
    throw Error("Invalid recovery fraction");
  const { cash, normal, legs } = values(margin, snapshots);
  if (margin.reserved < 0n || margin.reserved > margin.cash)
    throw Error("Invalid reserved cash");
  let discount = 0n,
    admission = cash - margin.reserved * v03QuoteUnits(margin.version).perAtom;
  for (const leg of legs) {
    if (![0, 1, 2].includes(leg.risk.settlementStatus))
      throw Error("Unsupported settlement status");
    if (leg.claim < 0n) admission += leg.claim;
    else if (leg.risk.settlementStatus !== 0)
      discount += leg.claim * (bps - recoveryBps);
  }
  return {
    normalSurplusBps: normal,
    scenarioSurplusBps: normal - discount,
    admission,
  };
}
function refresh(
  margin: CrossMargin,
  state: ReturnType<typeof values>,
): Certificate {
  const active = state.legs.filter((l) => l.active);
  const allocations = new Map<number, bigint>();
  const policyVersions = new Map(
    state.legs.map((l) => [l.market, policy(l.risk)]),
  );
  if (active.length) {
    // Signed equal shares of exact maintenance surplus. The final market keeps the integer remainder.
    const equal = state.normal / BigInt(active.length);
    let remaining = state.normal;
    for (const [i, leg] of active.entries()) {
      const share = i + 1 === active.length ? remaining : equal;
      allocations.set(leg.market, share - leg.individual);
      remaining -= share;
    }
    if (
      [...allocations.values()].reduce((n, v) => n + v, 0n) !== state.effective
    )
      throw Error("Cross allocation conservation");
  }
  return {
    marginSequence: margin.sequence,
    allocations,
    policy: policyVersions,
  };
}
export type CrossCandidateState =
  "clear" | "breached-leg" | "exact-breach" | "policy-review";
type Row = {
  fence: BlockFence;
  scope: string;
  financial: string;
  closed: boolean;
  certificate: Certificate;
  state: CrossCandidateState;
  dependencies: number[];
  riskSequences: Map<number, bigint>;
};

/** Full-scan discovery prototype. Call on a single coherent finalized margin/markets read.
 * A market update schedules every reverse dependency, including already-breached and flat claims.
 * A candidate always requires separate authoritative on-chain evaluation before a transfer. */
export class CrossCandidateIndex {
  private readonly rows = new Map<string, Row>();
  private readonly byMarket = new Map<number, Set<string>>();
  affected(market: number) {
    return [...(this.byMarket.get(market) ?? [])].sort();
  }
  candidates() {
    return [...this.rows]
      .filter(([, v]) => v.state !== "clear")
      .map(([key]) => key)
      .sort();
  }
  observe(
    key: string,
    fence: BlockFence,
    margin: CrossMargin,
    snapshots: readonly CrossSnapshot[],
    refreshCertificate = false,
  ) {
    const prior = this.rows.get(key);
    const scope = margin.domain + "/" + margin.version;
    const financial = [
      margin.cash,
      margin.closed,
      ...margin.slots.map((s) =>
        [
          s.market,
          s.q,
          s.basis,
          s.checkpoint,
          s.trading,
          s.funding,
          s.reservations,
          s.generation,
        ].join("/"),
      ),
    ].join("|");
    if (
      prior &&
      (prior.scope !== scope ||
        (prior.closed && margin.closed === 0) ||
        (prior.certificate.marginSequence === margin.sequence &&
          prior.financial !== financial))
    )
      throw Error("Conflicting cross portfolio identity or revision");
    if (
      !Number.isSafeInteger(fence.slot) ||
      fence.slot < 0 ||
      !fence.blockhash ||
      (prior &&
        (prior.fence.slot > fence.slot ||
          (prior.fence.slot === fence.slot &&
            prior.fence.blockhash !== fence.blockhash) ||
          prior.certificate.marginSequence > margin.sequence))
    )
      throw Error("Stale or conflicting cross snapshot");
    const state = values(margin, snapshots);
    const dependencies = state.legs.map((l) => l.market);
    if (
      prior &&
      state.legs.some(
        (l) => l.risk.sequence < (prior.riskSequences.get(l.market) ?? 0n),
      )
    )
      throw Error("Stale cross market risk sequence");
    const certificate =
      !prior ||
      prior.certificate.marginSequence !== margin.sequence ||
      refreshCertificate
        ? refresh(margin, state)
        : prior.certificate;
    const changed =
      dependencies.length !== certificate.policy.size ||
      state.legs.some(
        (l) => certificate.policy.get(l.market) !== policy(l.risk),
      );
    const review =
      changed || state.legs.some((l) => l.risk.settlementStatus !== 0);
    const hints = review
      ? []
      : state.legs
          .filter(
            (l) =>
              l.active &&
              l.individual + certificate.allocations.get(l.market)! <= 0n,
          )
          .map((l) => l.market);
    if (
      !review &&
      certificate.allocations.size &&
      state.normal <= 0n &&
      !hints.length
    )
      throw Error("Cross certificate missed exact maintenance breach");
    const kind: CrossCandidateState = review
      ? "policy-review"
      : !dependencies.length
        ? "clear"
        : state.normal <= 0n
          ? "exact-breach"
          : hints.length
            ? "breached-leg"
            : "clear";
    // Do all validation first. An incomplete snapshot must retain the previous candidate and dependencies.
    for (const market of prior?.dependencies ?? []) {
      const set = this.byMarket.get(market)!;
      set.delete(key);
      if (!set.size) this.byMarket.delete(market);
    }
    for (const market of dependencies) {
      const set = this.byMarket.get(market) ?? new Set<string>();
      set.add(key);
      this.byMarket.set(market, set);
    }
    this.rows.set(key, {
      fence: { ...fence },
      scope,
      financial,
      closed: margin.closed === 1,
      certificate,
      state: kind,
      dependencies,
      riskSequences: new Map(
        state.legs.map((l) => [l.market, l.risk.sequence]),
      ),
    });
    return {
      kind,
      normalSurplusBps: state.normal,
      effectiveBps: state.effective,
      allocations: new Map(certificate.allocations),
      hints,
      dependencies: [...dependencies],
    };
  }
}
