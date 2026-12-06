import { readFileSync } from "node:fs";
import type { Client } from "pg";
import { unwrapOption } from "@solana/kit";
import * as sdk from "@rivalt/sdk/v03";
import * as orders from "@rivalt/sdk/v03-orders";
import { riskPageAddress, v03QuoteUnits } from "@rivalt/sdk/v03-preparation";
import { json } from "./events.js";
import {
  validateBlockChain,
  type BlockFence,
  type FinalizedBlock,
} from "./finalized-block.js";
import { unifiedJournal } from "./unified-replay.js";
import { programData } from "./v03-program-data.js";

const program = sdk.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
export const initializeV03RiskProjection = (db: Client) =>
  db.query(readFileSync(new URL("./v03-risk.sql", import.meta.url), "utf8"));

export type V03RiskDeployment = {
  genesis: string;
  schema: 1 | 2 | 3 | 4 | 5 | 6 | 7;
  start: BlockFence;
};
export function v03RiskNamespace(deployment: V03RiskDeployment) {
  return [
    deployment.genesis,
    program,
    deployment.schema,
    deployment.start.slot,
    deployment.start.blockhash,
  ].join("/");
}

function pageAddress(
  market: number,
  shard: number,
  side: number,
  page: bigint,
) {
  if (side !== 0 && side !== 1) throw Error("Invalid risk page side");
  return riskPageAddress({
    market,
    shard,
    side: side === 0 ? "long" : "short",
    index: page,
  });
}

async function projectMember(
  db: Client,
  ns: string,
  event: sdk.TickMembershipChangedEvent,
) {
  const prior = unwrapOption(event.before),
    next = unwrapOption(event.after);
  let address: string | null = null;
  for (const ref of [prior, next]) {
    if (!ref) continue;
    if (
      !ref.generation ||
      !ref.incarnation ||
      !ref.q ||
      ref.offset > 63 ||
      Number(ref.q < 0n) !== ref.side
    )
      throw Error("Invalid isolated risk reference");
    const page = await pageAddress(
      event.market,
      event.shard,
      ref.side,
      ref.pageId,
    );
    await db.query(
      `INSERT INTO v03_risk_cells VALUES ($1,$2,$3,$4,$5)
      ON CONFLICT (deployment,address,incarnation,cell) DO UPDATE
      SET generation=greatest(v03_risk_cells.generation,EXCLUDED.generation)`,
      [ns, page, String(ref.incarnation), ref.offset, String(ref.generation)],
    );
    if (ref === next) address = page;
  }
  // New execution records are prepared flat at sequence one. Every subsequent
  // isolated fill or risk-aware cash release publishes exactly one transition.
  if (event.sequence === 2n && prior === null) {
    await db.query(
      "INSERT INTO v03_risk_members(deployment,position,domain,market,shard,sequence) VALUES($1,$2,$3,$4,$5,1)",
      [ns, event.position, event.domain, event.market, event.shard],
    );
  }
  const result = await db.query(
    `UPDATE v03_risk_members SET sequence=$6,ref=$7,address=$8,incarnation=$9,cell=$10
    WHERE deployment=$1 AND position=$2 AND domain=$3 AND market=$4 AND shard=$5
      AND sequence=$6::numeric-1 AND ref IS NOT DISTINCT FROM $11::jsonb`,
    [
      ns,
      event.position,
      event.domain,
      event.market,
      event.shard,
      String(event.sequence),
      next && json(next),
      address,
      next && String(next.incarnation),
      next?.offset ?? null,
      prior && json(prior),
    ],
  );
  if (result.rowCount !== 1)
    throw Error("Missing or conflicting prior tick membership");
}

async function projectRestingOrder(db: Client, ns: string, e: orders.RestingOrderChangedEvent) {
  const open = e.status === 1;
  if (![1,2,3,4].includes(e.status) || open !== (e.remaining > 0n) || e.revision < 1n ||
      e.generation < 1n || (!open && (e.risk !== 0n || e.feeLeft !== 0n)))
    throw Error("Invalid durable order event");
  const key = [ns,e.margin,String(e.id)];
  const prior = (await db.query(
    "SELECT revision,status,held,financial,market FROM v03_resting_orders WHERE deployment=$1 AND margin_address=$2 AND order_id=$3",key)).rows[0];
  if (prior ? (BigInt(prior.revision)+1n !== e.revision || prior.status !== 1 ||
      prior.financial !== e.financial || Number(prior.market) !== e.market) : (e.revision !== 1n || !open))
    throw Error("Missing or conflicting durable order revision");
  const held = e.risk + e.feeLeft;
  const before = e.reserved + BigInt(prior?.held ?? 0) - held;
  await db.query(`INSERT INTO v03_order_balances VALUES ($1,$2,0) ON CONFLICT DO NOTHING`,[ns,e.financial]);
  const written = await db.query(
    "UPDATE v03_order_balances SET reserved=$3 WHERE deployment=$1 AND financial=$2 AND reserved=$4",
    [ns,e.financial,String(e.reserved),String(before)]);
  if (written.rowCount !== 1) throw Error("Durable order reservations do not reconcile");
  await db.query(`INSERT INTO v03_resting_orders VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
    ON CONFLICT(deployment,margin_address,order_id) DO UPDATE SET revision=excluded.revision,status=excluded.status,
      held=excluded.held,trigger=excluded.trigger,trigger_price=excluded.trigger_price,expiry_slot=excluded.expiry_slot,
      expiry_time=excluded.expiry_time,payload=excluded.payload`,
    [...key,e.financial,e.market,String(e.revision),e.status,String(held),e.terms.trigger,String(e.terms.triggerPrice),
     String(e.expirySlot),String(e.expiryTime),json(e)]);
}

async function projectAdlOrders(db: Client, ns: string, e: orders.AdlOrdersReleasedEvent) {
  const before = e.orders.reduce((total, o) => total + o.released, e.reservedAfter);
  if (!e.orders.length || new Set(e.orders.map(o => o.id)).size !== e.orders.length)
    throw Error("Invalid ADL cancellation set");
  let remaining = before;
  for (const o of e.orders) {
    remaining -= o.released;
    const terminal = json({ revision: o.revision, status: 3, remaining: 0n, risk: 0n, feeLeft: 0n, reserved: remaining });
    const result = await db.query(
      `UPDATE v03_resting_orders SET revision=$6, status=3, held=0, payload=payload || $8::jsonb
       WHERE deployment=$1 AND margin_address=$2 AND financial=$3 AND market=$4 AND order_id=$5
       AND status=1 AND revision+1=$6 AND held=$7`,
      [ns, e.margin, e.financial, e.market, String(o.id), String(o.revision), String(o.released), terminal]);
    if (result.rowCount !== 1) throw Error("Missing live order or incorrect ADL release");
  }
  const balance = await db.query(
    "UPDATE v03_order_balances SET reserved=$3 WHERE deployment=$1 AND financial=$2 AND reserved=$4",
    [ns, e.financial, String(e.reservedAfter), String(before)]);
  if (balance.rowCount !== 1) throw Error("ADL reservation release does not reconcile");
}

function decodeRisk(bytes: Buffer) {
  const prefix = bytes.subarray(0, 8);
  if (prefix.equals(Buffer.from(orders.ADL_ORDERS_RELEASED_EVENT_DISCRIMINATOR)))
    return { kind: "adl_orders" as const, event: orders.parseAdlOrdersReleasedEvent(bytes) };
  if (prefix.equals(Buffer.from(orders.RESTING_ORDER_CHANGED_EVENT_DISCRIMINATOR)))
    return { kind: "resting_order" as const, event: orders.parseRestingOrderChangedEvent(bytes) };
  if (prefix.equals(Buffer.from(sdk.RISK_PAGE_PREPARED_EVENT_DISCRIMINATOR)))
    return {
      kind: "page" as const,
      event: sdk.parseRiskPagePreparedEvent(bytes),
    };
  if (
    prefix.equals(Buffer.from(sdk.TICK_MEMBERSHIP_CHANGED_EVENT_DISCRIMINATOR))
  )
    return {
      kind: "member" as const,
      event: sdk.parseTickMembershipChangedEvent(bytes),
    };
  if (prefix.equals(Buffer.from(sdk.COHORT_TAKEN_OVER_EVENT_DISCRIMINATOR)))
    return {
      kind: "closure" as const,
      event: sdk.parseCohortTakenOverEvent(bytes),
    };
  if (
    prefix.equals(Buffer.from(sdk.RECEIPT_MEMBER_SETTLED_EVENT_DISCRIMINATOR))
  )
    return {
      kind: "receipt_member" as const,
      event: sdk.parseReceiptMemberSettledEvent(bytes),
    };
  if (prefix.equals(Buffer.from(sdk.RECEIPT_FINALIZED_EVENT_DISCRIMINATOR)))
    return {
      kind: "receipt_final" as const,
      event: sdk.parseReceiptFinalizedEvent(bytes),
    };
  if (prefix.equals(Buffer.from(sdk.ADL_AUTHORIZED_EVENT_DISCRIMINATOR)))
    return {
      kind: "adl_authorized" as const,
      event: sdk.parseAdlAuthorizedEvent(bytes),
    };
  if (prefix.equals(Buffer.from(sdk.ADL_PAIR_CLOSED_EVENT_DISCRIMINATOR)))
    return {
      kind: "adl_pair" as const,
      event: sdk.parseAdlPairClosedEvent(bytes),
    };
  if (
    prefix.equals(Buffer.from(sdk.DEFAULT_RECOVERY_ENTERED_EVENT_DISCRIMINATOR))
  )
    return {
      kind: "default_recovery" as const,
      event: sdk.parseDefaultRecoveryEnteredEvent(bytes),
    };
  if (prefix.equals(Buffer.from(sdk.CROSS_SESSION_CHANGED_EVENT_DISCRIMINATOR)))
    return { kind: "cross_session" as const, event: sdk.parseCrossSessionChangedEvent(bytes) };
  if (prefix.equals(Buffer.from(sdk.CROSS_PAYOUT_GATE_CHANGED_EVENT_DISCRIMINATOR)))
    return { kind: "cross_hold" as const, event: sdk.parseCrossPayoutGateChangedEvent(bytes) };
  if (prefix.equals(Buffer.from(sdk.CROSS_LEG_TAKEN_EVENT_DISCRIMINATOR)))
    return { kind: "cross_take" as const, event: sdk.parseCrossLegTakenEvent(bytes) };
  if (prefix.equals(Buffer.from(sdk.CROSS_DEBT_COLLECTED_EVENT_DISCRIMINATOR)))
    return { kind: "cross_collect" as const, event: sdk.parseCrossDebtCollectedEvent(bytes) };
  return null;
}

/** Apply a complete finalized block from readFinalizedBlock. The caller supplies a dedicated client.
 * Bind start to the finalized parent of the fresh deployment's ingestion range. */
export async function projectV03RiskBlock(
  db: Client,
  deployment: V03RiskDeployment,
  block: FinalizedBlock,
) {
  const ns = v03RiskNamespace(deployment);
  const fence = { slot: block.slot, blockhash: block.blockhash };
  validateBlockChain([block], null, fence);
  await db.query("BEGIN");
  try {
    await db.query("SELECT pg_advisory_xact_lock(hashtextextended($1,0))", [
      ns,
    ]);
    const previous = await db.query(
      "SELECT slot,blockhash,manifest FROM v03_risk_blocks WHERE deployment=$1 AND slot=$2",
      [ns, block.slot],
    );
    if (previous.rowCount) {
      if (
        previous.rows[0].blockhash !== block.blockhash ||
        previous.rows[0].manifest !== block.signatureDigest
      )
        throw Error("Conflicting finalized risk block");
      await db.query("COMMIT");
      return;
    }
    const last = (
      await db.query(
        "SELECT slot,blockhash FROM v03_risk_blocks WHERE deployment=$1 ORDER BY slot DESC LIMIT 1",
        [ns],
      )
    ).rows[0];
    validateBlockChain(
      [block],
      last
        ? { slot: Number(last.slot), blockhash: last.blockhash }
        : deployment.start,
      fence,
    );
    for (const { signature, tx } of block.transactions) {
      if (tx.transaction.signatures[0] !== signature)
        throw Error("Incorrect finalized risk transaction identity");
      if (tx.meta.err !== null) continue;
      const keys = [
        ...tx.transaction.message.accountKeys,
        ...(tx.meta.loadedAddresses?.readonly ?? []),
        ...(tx.meta.loadedAddresses?.writable ?? []),
      ];
      if (!keys.includes(program)) continue;
      if (
        !Array.isArray(tx.meta.logMessages) ||
        tx.meta.logMessages.some((s: string) => s.startsWith("Log truncated"))
      )
        throw Error("Incomplete finalized risk logs");
      const expectsClearing = tx.transaction.message.instructions.some(
        (ix: { programIdIndex: number }) =>
          tx.transaction.message.accountKeys[ix.programIdIndex] === program,
      );
      if (
        expectsClearing &&
        !tx.meta.logMessages.includes("Program " + program + " invoke [1]")
      )
        throw Error("Missing clearing invocation in finalized risk logs");
      if(deployment.schema===7){
        for(const row of await unifiedJournal(tx)){
          await db.query("INSERT INTO unified_execution_journal(deployment,signature,instruction_index,log_index,slot,kind,payload) VALUES($1,$2,$3,$4,$5,$6,$7)",[ns,signature,row.instruction,row.log,block.slot,row.kind,json(row.body)]);
        }
      }
      const allocations = new Map<string, { market: number; backing: bigint; credit: bigint; dust: bigint }>();
      const releases = new Map<string, number>();
      const perAtom = v03QuoteUnits(deployment.schema).perAtom;
      for (const { index, bytes } of programData(tx.meta, program)) {
        const row = decodeRisk(bytes);
        if (!row) continue;
        if (row.event.schema !== deployment.schema)
          throw Error("Risk event schema mismatch");
        await db.query(
          "INSERT INTO v03_risk_events VALUES($1,$2,$3,$4,$5,$6)",
          [ns, signature, index, block.slot, row.kind, json(row.event)],
        );
        if (row.kind === "page") {
          const p = row.event;
          if (
            p.page !==
              (await pageAddress(p.market, p.shard, p.side, p.pageId)) ||
            p.incarnation !== 1n
          )
            throw Error("Noncanonical prepared risk page");
          await db.query(
            "INSERT INTO v03_risk_pages VALUES($1,$2,$3,$4,$5,$6,$7)",
            [
              ns,
              p.market,
              p.shard,
              p.side,
              String(p.pageId),
              String(p.incarnation),
              p.page,
            ],
          );
        } else if (row.kind === "adl_orders") {
          const e = row.event;
          if (deployment.schema < 6 || releases.has(e.financial)) throw Error("Unexpected ADL order batch");
          releases.set(e.financial, e.market);
          await projectAdlOrders(db, ns, e);
        } else if (row.kind === "resting_order") {
          if (deployment.schema < 6) throw Error("Unexpected durable order schema");
          await projectRestingOrder(db, ns, row.event);
        } else if (row.kind === "cross_session") {
          const e = row.event;
          if (deployment.schema < 5 || e.sessionId === 0n) throw Error("Invalid cross session");
          const key = [e.margin, e.sessionId, e.step].join("/");
          const batch = allocations.get(key);
          if (batch && batch.backing !== batch.credit + batch.dust)
            throw Error("Cross collection does not reconcile with funded custody");
          allocations.delete(key);
          const fields = [ns,e.margin,String(e.sessionId),String(e.step),String(e.marginSequence),e.completed,
              String(e.normalSurplusBps),String(e.conservativeSurplusBps)];
          if (e.step === 0n) {
            if (e.completed || e.normalSurplusBps > 0n) throw Error("Invalid initial cross session");
            await db.query("INSERT INTO v03_cross_sessions VALUES($1,$2,$3,$4,$5,$6,$7,$8)", fields);
          } else {
            const saved = await db.query(
              `UPDATE v03_cross_sessions SET step=$4,margin_sequence=$5,completed=$6,normal_surplus=$7,conservative_surplus=$8
               WHERE deployment=$1 AND margin_address=$2 AND session_id=$3 AND step=$4::numeric-1
                 AND margin_sequence<$5 AND NOT completed`, fields);
            if (saved.rowCount !== 1) throw Error("Missing cross session step");
          }
        } else if (row.kind === "cross_hold") {
          const e = row.event;
          if (deployment.schema < 5 || e.sessionId === 0n || e.defaultEpoch === 0n ||
              (e.added ? e.debtUnits <= 0n || e.status === 0 : e.debtUnits !== 0n))
            throw Error("Invalid cross payout restriction");
          const key = [ns,e.margin,String(e.sessionId),e.market];
          if (e.added) await db.query("INSERT INTO v03_cross_holds VALUES($1,$2,$3,$4)", key);
          else {
            const saved = await db.query(
              "DELETE FROM v03_cross_holds WHERE deployment=$1 AND margin_address=$2 AND session_id=$3 AND market=$4",key);
            if (saved.rowCount !== 1) throw Error("Missing prior cross payout restriction");
          }
        } else if (row.kind === "cross_collect") {
          const e = row.event;
          const key = [e.margin, e.sessionId, e.step].join("/");
          const prior = allocations.get(key);
          if (deployment.schema < 5 || e.remainingDebt < 0n || e.poolCredit < 0n ||
              e.dustCredit < 0n || e.dustCredit >= perAtom || (e.dustCredit > 0n && e.poolCredit === 0n) ||
              (prior && (e.market <= prior.market || (prior.dust > 0n && e.poolCredit > 0n))))
            throw Error("Invalid cross collection allocation");
          const backing = (prior?.backing ?? 0n) + e.atoms * perAtom;
          const credit = (prior?.credit ?? 0n) + e.poolCredit;
          if (backing < credit || backing - credit >= perAtom)
            throw Error("Cross collection prefix exceeds its funded backing");
          allocations.set(key, {market: e.market, backing, credit, dust: (prior?.dust ?? 0n) + e.dustCredit});
        } else if (row.kind === "cross_take") {
          const e = row.event;
          if (deployment.schema < 5 || e.lots === 0n || e.price <= 0n || e.previousSurplusBps > 0n)
            throw Error("Invalid forced cross transfer");
        } else if (row.kind === "default_recovery") {
          if (
            deployment.schema < 4 ||
            row.event.deficit <= 0n ||
            row.event.epoch === 0n
          )
            throw Error("Invalid scoped default recovery");
        } else if (row.kind === "adl_authorized") {
          const e = row.event;
          if (
            deployment.schema < 4 ||
            e.observedDeficit <= 0n ||
            e.epoch <= 0n
          )
            throw Error("Invalid emergency authorization");
          await db.query(
            "INSERT INTO v03_adl_authorizations(deployment,permit_address,market,domain,epoch,evidence,keeper) VALUES($1,$2,$3,$4,$5,$6,$7)",
            [
              ns,
              e.authorization,
              e.market,
              e.domain,
              String(e.epoch),
              e.evidence,
              e.keeper,
            ],
          );
        } else if (row.kind === "adl_pair") {
          const e = row.event;
          for (const key of [e.source, e.opposite])
            if (releases.get(key) === e.market) releases.delete(key);
          if (releases.size) throw Error("Order release outside the matched ADL pair");
          if (
            deployment.schema < 4 ||
            e.source === e.opposite ||
            e.closedLots <= 0n ||
            e.aggregateNotional <= 0n ||
            e.sacrifice <= 0n ||
            e.collected < 0n ||
            e.externalDelta !== 0n ||
            e.claimsDelta !== e.collected ||
            e.resourcesDelta !== e.collected
          )
            throw Error("Invalid paired emergency settlement");
          const updated = await db.query(
            "UPDATE v03_adl_authorizations SET close_signature=$6,closed_lots=$7,aggregate_notional=$8 WHERE deployment=$1 AND permit_address=$2 AND market=$3 AND domain=$4 AND epoch=$5 AND close_signature IS NULL",
            [
              ns,
              e.authorization,
              e.market,
              e.domain,
              String(e.epoch),
              signature,
              String(e.closedLots),
              String(e.aggregateNotional),
            ],
          );
          if (updated.rowCount !== 1)
            throw Error("Missing or consumed ADL authorization");
        } else if (row.kind === "closure") {
          const { origin, market, nextGeneration } = row.event;
          if (
            deployment.schema < 4 ||
            nextGeneration !== origin.generation + 1n ||
            origin.sourcePage !==
              (await pageAddress(
                market,
                origin.riskShard,
                origin.side,
                origin.pageId,
              ))
          )
            throw Error("Invalid retired cohort");
          const updated = await db.query(
            `UPDATE v03_risk_cells SET generation=$6
             WHERE deployment=$1 AND address=$2 AND incarnation=$3 AND cell=$4 AND generation=$5`,
            [
              ns,
              origin.sourcePage,
              String(origin.incarnation),
              origin.offset,
              String(origin.generation),
              String(nextGeneration),
            ],
          );
          if (updated.rowCount !== 1)
            throw Error("Missing active generation at closure");
          const e = row.event;
          await db.query(
            `INSERT INTO v03_receipt_balances
            (deployment,receipt,market,domain,members_remaining,signed_remaining,claim_reserved,refund_reserved,written_off,sequence)
            VALUES($1,$2,$3,$4,$5,$6,$7,$8,0,1)`,
            [
              ns,
              e.receipt,
              e.market,
              e.domain,
              e.members,
              String(e.equity),
              String(e.claimReserve),
              String(e.refundReserve),
            ],
          );
        } else if (row.kind === "receipt_member") {
          const e = row.event;
          const posted = await db.query(
            `UPDATE v03_receipt_balances
            SET members_remaining=$5,signed_remaining=$6,claim_reserved=claim_reserved-$7,written_off=written_off+$8,sequence=$9
            WHERE deployment=$1 AND receipt=$2 AND market=$3 AND domain=$4 AND NOT finalized
              AND members_remaining=$5::bigint+1 AND signed_remaining=$6::numeric+$7::numeric-$8::numeric
              AND claim_reserved>=$7 AND sequence=$9::numeric-1`,
            [
              ns,
              e.receipt,
              e.market,
              e.domain,
              e.remaining,
              String(e.signedRemaining),
              String(e.funded),
              String(e.debtWrittenOff),
              String(e.sequence),
            ],
          );
          if (posted.rowCount !== 1)
            throw Error("Receipt member does not reconcile with frozen totals");
        } else if (row.kind === "receipt_final") {
          const e = row.event;
          const posted = await db.query(
            `UPDATE v03_receipt_balances
            SET finalized=true,claim_reserved=0,refund_reserved=0,sequence=$5
            WHERE deployment=$1 AND receipt=$2 AND market=$3 AND domain=$4 AND NOT finalized AND members_remaining=0
              AND signed_remaining=0 AND sequence=$5::numeric-1 AND written_off=$6`,
            [
              ns,
              e.receipt,
              e.market,
              e.domain,
              String(e.sequence),
              String(e.writtenOff),
            ],
          );
          if (posted.rowCount !== 1)
            throw Error("Receipt finalized with unreconciled members");
        } else {
          await projectMember(db, ns, row.event);
        }
      }
      if (releases.size) throw Error("ADL order release lacks a committed pair");
      if (allocations.size) throw Error("Missing cross collection session checkpoint");
    }
    await db.query("INSERT INTO v03_risk_blocks VALUES($1,$2,$3,$4)", [
      ns,
      block.slot,
      block.blockhash,
      block.signatureDigest,
    ]);
    await db.query("COMMIT");
  } catch (error) {
    await db.query("ROLLBACK");
    throw error;
  }
}
