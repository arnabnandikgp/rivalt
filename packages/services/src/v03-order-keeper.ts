import { blockhash, type Address, type Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import type { Client, Pool } from "pg";
import { packedOrderAddress } from "@rivalt/sdk/packed-orders";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS } from "@rivalt/sdk/v03-orders";
import {
  orderPda,
  orderRevisionValue,
  type OrderRevisionAuthority,
} from "./v03-order-original.js";
import type { Queue } from "./queue.js";

/** The market mark only shortlists work. Clearing rechecks the trigger and the full route. */
export async function discoverRestingOrders(
  pool: Client | Pool,
  deployment: string,
  market: number,
  mark: bigint,
  after: { margin: string; id: bigint } | null,
  limit: number,
) {
  if (
    !Number.isInteger(limit) ||
    limit < 1 ||
    limit > 256 ||
    !Number.isInteger(market) ||
    market < 0 ||
    mark <= 0n
  )
    throw RangeError("Invalid order discovery bounds");
  return (
    await pool.query(
      `SELECT margin_address,order_id,financial,revision,payload FROM v03_resting_orders
    WHERE deployment=$1 AND market=$2 AND status=1 AND
      (trigger=0 OR (trigger=1 AND trigger_price<=$3) OR (trigger=2 AND trigger_price>=$3)) AND
      (margin_address,order_id)>($4,$5::numeric) ORDER BY margin_address,order_id LIMIT $6`,
      [
        deployment,
        market,
        String(mark),
        after?.margin ?? "",
        String(after?.id ?? 0n),
        limit,
      ],
    )
  ).rows;
}

/** Recover a committed original before rebuilding quotes or signing. A changed order revision
 * can never establish that a missing signature failed. Only the queue's finalized witness
 * can authorize expiry and a new attempt for the same revision. */
export async function stageOrderOriginal(
  queue: Queue & { fundingSchema: number },
  margin: Address,
  id: bigint,
  revision: bigint,
  payer: Keypair,
  instruction: () => Promise<Instruction>,
  position?: Address,
) {
  const { pool, runId } = queue.store;
  if (position !== undefined && queue.fundingSchema !== 7)
    throw Error("Unsupported packed order profile");
  const account =
    position === undefined
      ? (await orderPda(margin, id))[0]
      : await packedOrderAddress(margin, position, id);
  if (queue.fundingSchema !== 6 && queue.fundingSchema !== 7)
    throw Error("Unsupported durable order deployment");
  const authority: OrderRevisionAuthority = {
    schema: queue.fundingSchema,
    position,
    kind: "v03OrderRevision",
    account,
    margin,
    orderId: String(id),
    value: String(revision),
  };
  const prefix = "v03:order:" + margin + ":" + id + ":" + revision + ":";
  const previous = (
    await pool.query(
      `SELECT request_id,status,blockhash FROM service_intents WHERE run_id=$1 AND
      starts_with(request_id,$2) ORDER BY created_at DESC,request_id DESC LIMIT 1`,
      [runId, prefix],
    )
  ).rows[0];
  if (previous && !["failed", "expired-unexecuted"].includes(previous.status))
    return String(previous.request_id);
  const { value } = await queue.rpc.call("getAccountInfo", [
    account,
    { encoding: "base64", commitment: "finalized" },
  ]);
  if (
    !value ||
    value.owner !== RIVALT_V03_CLEARING_PROGRAM_ADDRESS ||
    value.executable ||
    value.data[1] !== "base64" ||
    (await orderRevisionValue(
      authority,
      Buffer.from(value.data[0], "base64"),
    )) !== revision
  )
    return null;
  const lifetime = (
    await queue.rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }])
  ).value;
  if (previous?.blockhash === lifetime.blockhash) return null;
  const attempt = previous
    ? Number(String(previous.request_id).slice(prefix.length)) + 1
    : 0;
  if (!Number.isSafeInteger(attempt) || attempt < 0)
    throw Error("Invalid order attempt");
  const request = prefix + attempt;
  const signed = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: blockhash(lifetime.blockhash),
          lastValidBlockHeight: BigInt(lifetime.lastValidBlockHeight),
        };
      },
    },
    payer,
    [await instruction()],
    {
      computeUnitLimit: 1_400_000,
      heapSize: 256 * 1024,
      loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
    },
  );
  try {
    await queue.put(
      request,
      Buffer.from(signed.transaction.serialize()).toString("base64"),
      authority,
    );
  } catch (e) {
    if (
      !(e instanceof Error) ||
      e.message !== "Idempotency key has different signed bytes" ||
      !(await queue.get(request))
    )
      throw e;
  }
  return request;
}
