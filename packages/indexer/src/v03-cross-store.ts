/** Durable discovery from one finalized bank. Only clearing can authorize a forced transfer. */
import {
  getProgramDerivedAddress,
  getAddressEncoder,
  getU16Encoder,
  getU32Encoder,
  type Address,
} from "@solana/kit";
import type { Client } from "pg";
import * as v from "@rivalt/sdk/v03";
import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
  v03QuoteUnits,
} from "@rivalt/sdk/v03-preparation";
import { CrossCandidateIndex, type CrossRisk } from "./v03-cross-candidates.js";
import {
  v03RiskNamespace,
  type V03RiskDeployment,
} from "./v03-risk-projection.js";
import type { BlockFence } from "./finalized-block.js";
import type { Rpc } from "./rpc.js";

const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const addressBytes = getAddressEncoder(),
  idBytes = getU32Encoder(),
  bps = 10000n;
const pda = async (
  ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
) => (await getProgramDerivedAddress({ programAddress: program, seeds }))[0];

type SavedBook = {
  fence: BlockFence;
  margin: string;
  markets: { id: number; state: string; risk: string }[];
};
function decode(schema: number, book: SavedBook) {
  const ma = getV03MarginDecoder(schema).decode(
    Buffer.from(book.margin, "base64"),
  );
  const snapshots = book.markets.map((m) => {
    const bytes = Buffer.from(m.state, "base64"),
      state = v.getMarketStateDecoder().decode(bytes);
    const risk = getV03MarketRiskEntryDecoder(schema).decode(
      Buffer.from(m.risk, "base64"),
    );
    if (
      bytes.length !== v.getMarketStateSize() ||
      !state.discriminator.every(
        (b, i) => b === v.MARKET_STATE_DISCRIMINATOR[i],
      ) ||
      state.version !== schema ||
      state.market !== risk.market ||
      risk.marketId !== m.id ||
      risk.domain !== ma.domain
    )
      throw Error("Invalid finalized cross-market binding");
    return { risk, marketRevision: state.revision };
  });
  if (
    ma.slots.length !== snapshots.length ||
    ma.slots.some((s, i) => s.market !== snapshots[i].risk.marketId)
  )
    throw Error("Packed cross markets changed during discovery");
  return { ma, snapshots };
}
function raw(
  a: { owner: Address; executable: boolean; data: [string, string] } | null,
) {
  if (a?.owner !== program || a.executable || a.data[1] !== "base64")
    throw Error("Missing finalized clearing account");
  return a.data[0];
}

async function readBook(
  rpc: Pick<Rpc, "call">,
  deployment: V03RiskDeployment,
  margin: Address,
  domainId: number,
) {
  const discovery = await rpc.call("getAccountInfo", [
    margin,
    {
      commitment: "finalized",
      encoding: "base64",
      minContextSlot: deployment.start.slot,
    },
  ]);
  const schema = deployment.schema,
    original = getV03MarginDecoder(schema).decode(
      Buffer.from(raw(discovery.value), "base64"),
    );
  const domainBytes = getU16Encoder().encode(domainId);
  if (
    original.mode !== 1 ||
    original.kind !== 0 ||
    (await pda("domain", domainBytes)) !== original.domain ||
    (await pda(
      "margin",
      addressBytes.encode(original.owner),
      idBytes.encode(original.id),
    )) !== margin
  )
    throw Error("Noncanonical cross portfolio");
  const markets = await Promise.all(
    original.slots.map(async (s) => {
      const id = idBytes.encode(s.market);
      return {
        id: s.market,
        market: await pda("market", id),
        state: await pda("mstate", id),
        risk: await pda("risk_snap", domainBytes, id),
      };
    }),
  );
  const bank = await rpc.call("getMultipleAccounts", [
    [margin, ...markets.flatMap((m) => [m.state, m.risk])],
    {
      encoding: "base64",
      commitment: "finalized",
      minContextSlot: discovery.context.slot,
    },
  ]);
  if (bank.value.length !== 1 + 2 * markets.length)
    throw Error("Incomplete finalized cross book");
  const block = await rpc.call("getBlock", [
    bank.context.slot,
    { commitment: "finalized", transactionDetails: "none", rewards: false },
  ]);
  if (!block?.blockhash) throw Error("Missing finalized cross bank");
  const book: SavedBook = {
    fence: { slot: bank.context.slot, blockhash: block.blockhash },
    margin: raw(bank.value[0]),
    markets: markets.map((m, i) => ({
      id: m.id,
      state: raw(bank.value[1 + 2 * i]),
      risk: raw(bank.value[2 + 2 * i]),
    })),
  };
  const { ma, snapshots } = decode(schema, book);
  if (
    ma.owner !== original.owner ||
    ma.id !== original.id ||
    ma.domain !== original.domain ||
    snapshots.some((s, i) => s.risk.market !== markets[i].market)
  )
    throw Error("Conflicting finalized cross identity");
  return book;
}

const policyKey = (r: CrossRisk) =>
  [
    r.configRevision,
    r.riskPolicyVersion,
    r.defaultEpoch,
    r.settlementStatus,
  ].join("/");
function trigger(n: bigint, q: bigint) {
  // Long keys are floored and short keys are ceiled. Division truncates signed values toward zero.
  const quotient = n / q;
  if (n % q === 0n || n >= 0n) return quotient;
  return q > 0n ? quotient - 1n : quotient + 1n;
}

/** Each call gets a dedicated database client. The saved reference bank reconstructs the virtual
 * allocation; the latest bank retains pending reviews across a process restart. */
export async function observeCrossCandidate(
  db: Client,
  rpc: Pick<Rpc, "call">,
  deployment: V03RiskDeployment,
  margin: Address,
  domainId: number,
  refresh = false,
) {
  if ((await rpc.call("getGenesisHash")) !== deployment.genesis)
    throw Error("Cross candidate deployment mismatch");
  const next = await readBook(rpc, deployment, margin, domainId),
    ns = v03RiskNamespace(deployment);
  const current = decode(deployment.schema, next);
  await db.query("BEGIN");
  try {
    await db.query("SELECT pg_advisory_xact_lock(hashtextextended($1,0))", [
      ns + "/" + margin,
    ]);
    const old = (
      await db.query(
        "SELECT origin,latest FROM v03_cross_candidates WHERE deployment=$1 AND margin_address=$2",
        [ns, margin],
      )
    ).rows[0];
    const index = new CrossCandidateIndex();
    let origin = next;
    if (old) {
      for (const book of [old.origin, old.latest] as SavedBook[]) {
        const previous = decode(deployment.schema, book);
        index.observe(margin, book.fence, previous.ma, previous.snapshots);
      }
      if (
        old.latest.fence.slot === next.fence.slot &&
        JSON.stringify(
          old.latest.markets.map((m: SavedBook["markets"][number]) => [
            m.id,
            m.state,
            m.risk,
          ]),
        ) !== JSON.stringify(next.markets.map((m) => [m.id, m.state, m.risk]))
      )
        throw Error("Conflicting finalized cross-market observations");
      if (
        !refresh &&
        decode(deployment.schema, old.latest).ma.sequence ===
          current.ma.sequence
      )
        origin = old.origin;
    }
    const result = index.observe(
      margin,
      next.fence,
      current.ma,
      current.snapshots,
      refresh,
    );
    await db.query(
      `INSERT INTO v03_cross_candidates VALUES($1,$2,$3,$4,$5)
      ON CONFLICT(deployment,margin_address) DO UPDATE SET origin=EXCLUDED.origin,latest=EXCLUDED.latest,state=EXCLUDED.state`,
      [ns, margin, origin, next, result.kind],
    );
    await db.query(
      "DELETE FROM v03_cross_dependencies WHERE deployment=$1 AND margin_address=$2",
      [ns, margin],
    );
    for (const market of result.dependencies) {
      const slot = current.ma.slots.find((s) => s.market === market)!,
        risk = current.snapshots.find((s) => s.risk.marketId === market)!.risk;
      const a = result.allocations.get(market);
      const bound =
        slot.q !== 0n && a !== undefined
          ? trigger((slot.basis - slot.checkpoint) * bps - a, slot.q)
          : null;
      await db.query(
        "INSERT INTO v03_cross_dependencies VALUES($1,$2,$3,$4,$5,$6)",
        [
          ns,
          margin,
          market,
          Math.sign(Number(slot.q)),
          bound?.toString() ?? null,
          policyKey(risk),
        ],
      );
    }
    await db.query("COMMIT");
    return result;
  } catch (error) {
    await db.query("ROLLBACK");
    throw error;
  }
}

/** A previously flagged portfolio is always reconsidered on any dependency update.
 * Flat claim holders participate in policy invalidation even though they have no price key. */
export async function crossCandidatesForMarket(
  db: Client,
  deployment: V03RiskDeployment,
  risk: CrossRisk,
) {
  if (risk.version !== deployment.schema)
    throw Error("Cross candidate schema mismatch");
  const price = risk.price * v03QuoteUnits(risk.version).perPriceSubatom;
  const center = (price - risk.fundingIndex) * bps,
    mm = price * BigInt(risk.maintenanceBps);
  const records = await db.query(
    `SELECT d.margin_address FROM v03_cross_dependencies d
    JOIN v03_cross_candidates c USING (deployment,margin_address) WHERE deployment=$1 AND market=$2 AND
      (c.state<>'clear' OR $3 OR d.policy<>$4 OR (side=1 AND bound >= $5) OR (side=-1 AND bound <= $6))
    ORDER BY d.margin_address`,
    [
      v03RiskNamespace(deployment),
      risk.marketId,
      risk.settlementStatus !== 0,
      policyKey(risk),
      (center - mm).toString(),
      (center + mm).toString(),
    ],
  );
  return records.rows.map((r) => r.margin_address as Address);
}
