import type { Client } from "pg";
import type { BlockFence } from "./finalized-block.js";
import {
  v03RiskNamespace,
  type V03RiskDeployment,
} from "./v03-risk-projection.js";
import { v03QuoteUnits } from "@rivalt/sdk/v03-preparation";
import type { MarketRiskEntry, RiskLayout } from "@rivalt/sdk/v03";

/** Candidate discovery over a validated snapshot. Clearing rechecks eligibility at execution. */
export function classifyV03PrimaryCell(
  layout: Pick<RiskLayout, "version" | "market" | "domain" | "tickWidth">,
  risk: Pick<
    MarketRiskEntry,
    | "version"
    | "marketId"
    | "domain"
    | "configRevision"
    | "settlementStatus"
    | "price"
    | "fundingIndex"
    | "maintenanceBps"
  >,
  marketRevision: bigint,
  side: 0 | 1,
  page: bigint,
  offset: number,
): "safe" | "boundary" | "full" | "individual" {
  if (
    risk.version !== layout.version ||
    risk.marketId !== layout.market ||
    risk.domain !== layout.domain ||
    risk.configRevision !== marketRevision ||
    marketRevision <= 0n
  )
    throw Error("Unsynchronized market risk inputs");
  if (
    (side !== 0 && side !== 1) ||
    !Number.isInteger(offset) ||
    offset < 0 ||
    offset >= 64 ||
    layout.tickWidth <= 0n ||
    risk.price <= 0n ||
    !Number.isInteger(risk.maintenanceBps) ||
    risk.maintenanceBps < 0 ||
    risk.maintenanceBps >= 10000
  )
    throw Error("Invalid primary cell inputs");
  if (risk.settlementStatus !== 0) return "individual";
  const unit = v03QuoteUnits(risk.version).perPriceSubatom,
    bps = 10000n;
  const width = layout.tickWidth * unit * bps;
  const lower = (64n * page + BigInt(offset)) * width,
    upper = lower + width;
  const adjustment = BigInt(risk.maintenanceBps) * (side === 0 ? -1n : 1n);
  const threshold =
    risk.price * unit * (bps + adjustment) - risk.fundingIndex * bps;
  if (side === 0)
    return threshold <= lower
      ? "full"
      : threshold >= upper
        ? "safe"
        : "boundary";
  return threshold >= upper ? "full" : threshold < lower ? "safe" : "boundary";
}

export type V03IsolatedCandidate =
  | {
      kind: "full";
      page: string;
      offset: number;
      generation: string;
      members: number;
    }
  | {
      kind: "boundary" | "individual";
      page: string;
      offset: number;
      generation: string;
      position: string;
      sequence: string;
    };

/** The caller supplies canonical finalized account snapshots at fence and a dedicated DB connection.
 * Historical membership cannot be used for a newer snapshot. A restricted cell is an individual-review hint. */
export async function discoverV03Isolated(
  db: Client,
  deployment: V03RiskDeployment,
  fence: BlockFence,
  layout: RiskLayout,
  risk: MarketRiskEntry,
  marketRevision: bigint,
): Promise<V03IsolatedCandidate[]> {
  if (
    deployment.schema !== layout.version ||
    risk.version !== layout.version ||
    risk.marketId !== layout.market ||
    risk.domain !== layout.domain ||
    risk.configRevision !== marketRevision ||
    risk.sequence === 0n
  )
    throw Error("Unsynchronized market risk inputs");
  const ns = v03RiskNamespace(deployment);
  await db.query("BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY");
  try {
    const last = (
      await db.query(
        "SELECT slot,blockhash FROM v03_risk_blocks WHERE deployment=$1 ORDER BY slot DESC LIMIT 1",
        [ns],
      )
    ).rows[0];
    if (
      !last ||
      Number(last.slot) !== fence.slot ||
      last.blockhash !== fence.blockhash
    )
      throw Error("Unreconciled risk snapshot fence");
    const cells = await db.query(
      `SELECT p.side,p.page_id,c.address,c.cell,c.generation,c.members FROM v03_risk_totals c
      JOIN v03_risk_pages p USING(deployment,address,incarnation) WHERE c.deployment=$1 AND p.market=$2 AND c.members>0 ORDER BY c.address,c.cell`,
      [ns, layout.market],
    );
    const candidates: V03IsolatedCandidate[] = [];
    for (const cell of cells.rows) {
      const kind = classifyV03PrimaryCell(
        layout,
        risk,
        marketRevision,
        cell.side,
        BigInt(cell.page_id),
        cell.cell,
      );
      const identity = {
        page: String(cell.address),
        offset: Number(cell.cell),
        generation: String(cell.generation),
      };
      if (kind === "safe") continue;
      if (kind === "full") {
        candidates.push({ kind, ...identity, members: cell.members });
        continue;
      }
      const members = await db.query(
        "SELECT position,sequence,ref FROM v03_risk_members WHERE deployment=$1 AND address=$2 AND cell=$3 AND (ref->>'generation')::numeric=$4 ORDER BY position",
        [ns, cell.address, cell.cell, identity.generation],
      );
      for (const m of members.rows) {
        if (m.ref.generation !== identity.generation)
          throw Error("Conflicting risk member generation");
        // Only an exact individual check can clear a boundary hint. Restricted markets also need
        // non-affine claim data and their current recovery policy, so retain every member there.
        const q = BigInt(m.ref.q),
          mark = risk.price * v03QuoteUnits(risk.version).perPriceSubatom;
        if (
          kind === "individual" ||
          10000n * (q * (mark - risk.fundingIndex) - BigInt(m.ref.w)) <=
            (q < 0n ? -q : q) * mark * BigInt(risk.maintenanceBps)
        )
          candidates.push({
            kind,
            ...identity,
            position: m.position,
            sequence: m.sequence,
          });
      }
    }
    await db.query("COMMIT");
    return candidates;
  } catch (e) {
    await db.query("ROLLBACK");
    throw e;
  }
}
