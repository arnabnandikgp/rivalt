import { readFile } from "node:fs/promises";
import {
  getAddressEncoder,
  getBase58Decoder,
  getProgramDerivedAddress,
  getU16Encoder,
  blockhash,
} from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import pg from "pg";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as c from "@rivalt/sdk/v03";
import { compareObservations, sampleWindow } from "./funding-cohort.js";
import { nextV03FundingAction, readV03FundingReport, fundingObservation } from "@rivalt/sdk/v03-funding";
import { Rpc } from "../../indexer/src/rpc.js";
import { Queue } from "./queue.js";
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;

export async function openFundingQueue(databaseUrl: string, rpc: Rpc, runId: string, domainId: number, expectedGenesis: string) {
  return openV03Queue(databaseUrl, rpc, runId, domainId, expectedGenesis, "v03-funding");
}

export async function openV03Queue(
  databaseUrl: string,
  rpc: Rpc,
  runId: string,
  domainId: number,
  expectedGenesis: string, worker: "v03-funding" | "v03-orders",
) {
  const pda = (
    seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"],
  ) => getProgramDerivedAddress({ programAddress: program, seeds });
  const [domain] = await pda(["domain", getU16Encoder().encode(domainId)]);
  const [signing, bump] = await pda([
    "sign",
    getAddressEncoder().encode(domain),
  ]);
  const [genesis, info] = await Promise.all([
    rpc.call("getGenesisHash"),
    rpc.call("getAccountInfo", [
      signing,
      { commitment: "finalized", encoding: "base64" },
    ]),
  ]);
  if (
    genesis !== expectedGenesis ||
    !info.value ||
    info.value.owner !== program ||
    info.value.executable ||
    info.value.data[1] !== "base64"
  )
    throw new Error("Invalid funding deployment");
  const bytes = Buffer.from(info.value.data[0], "base64");
  if (
    bytes.length !== c.getOrderSigningDomainSize() ||
    !bytes
      .subarray(0, 8)
      .equals(Buffer.from(c.ORDER_SIGNING_DOMAIN_DISCRIMINATOR))
  )
    throw new Error("Invalid signing domain");
  const binding = c.getOrderSigningDomainDecoder().decode(bytes);
  if (
    binding.bump !== bump ||
    binding.domain !== domain ||
    ![2,3,4,5,6,7].includes(binding.version) ||
    (worker === "v03-orders" && ![6,7].includes(binding.version)) ||
    binding.signatureVersion !== binding.version ||
    getBase58Decoder().decode(binding.genesis) !== genesis
  )
    throw new Error("Wrong funding signing domain");
  const pool = new pg.Pool({ connectionString: databaseUrl, max: 4 });
  try {
    for (const f of [
      "../../indexer/src/schema.sql",
      "./schema.sql",
      "./liquidity-schema.sql",
    ])
      await pool.query(await readFile(new URL(f, import.meta.url), "utf8"));
    const fingerprint = JSON.stringify({
      program,
      genesis,
      domain,
      signing,
      schema: binding.version,
      worker,
    });
    await pool.query(
      `INSERT INTO runs(run_id,binding,state) VALUES($1,$2,'{}')
       ON CONFLICT (run_id) DO NOTHING`,
      [runId, fingerprint],
    );
    const stored = await pool.query(
      `SELECT 1 FROM runs WHERE run_id=$1 AND
         (binding=$2::jsonb OR ($3::boolean AND binding=($2::jsonb - 'worker')))`,
      [runId, fingerprint, worker === "v03-funding"],
    );
    if (stored.rowCount !== 1) throw new Error("Funding run identity changed");
    const queue = new Queue({ pool, runId }, rpc, program);
    await queue.prepare();
    return Object.assign(queue, { fundingSchema: binding.version as 2 | 3 | 4 | 5 | 6 | 7 });
  } catch (error) {
    await pool.end();
    throw error;
  }
}

/** Return an already-persisted original before doing discovery, signing or reserving more work.
 * Queue.step checks its finalized signature and only re-broadcasts the saved wire. */
export async function stageFundingOriginal(
  queue: Awaited<ReturnType<typeof openFundingQueue>>,
  domainId: number,
  marketId: number,
  payer: Keypair,
  reporter: Keypair,
  cohort?: { phase: 0 | 1; peer: Rpc; genesis: string },
) {
  const { pool, runId } = queue.store,
    scope = `v03:funding:${domainId}:${marketId}:`;
  const pending = await pool.query(
    "SELECT request_id FROM service_intents WHERE run_id=$1 AND starts_with(request_id,$2) AND status IN ('pending','unresolved') ORDER BY created_at,request_id LIMIT 1",
    [runId, scope],
  );
  if (pending.rowCount)
    return {
      kind: "original" as const,
      id: String(pending.rows[0].request_id),
    };
  const action = await nextV03FundingAction(
    queue.rpc,
    domainId,
    marketId,
    reporter,
    queue.fundingSchema,
  );
  if (action.kind !== "sample" && action.kind !== "finalize") return action;
  if (cohort && action.kind === "sample") {
    const until = sampleWindow(action.observation, cohort.phase);
    if (until > action.observation.time) return { kind: "other-reporter-window" as const, until };
    if (await cohort.peer.call("getGenesisHash") !== cohort.genesis)
      return { kind: "wrong-peer-bank" as const };
    const check = await readV03FundingReport(cohort.peer, domainId, marketId, queue.fundingSchema);
    if (check.kind !== "ready") return { kind: "peer-unavailable" as const, reason: check.kind };
    const peer = fundingObservation(check);
    const status = compareObservations(action.observation, peer);
    if (status !== "agreed") return { kind: status };
    if (sampleWindow(peer, cohort.phase) !== peer.time) return { kind: "window-ended" as const };
  }
  const cursor = (action.epoch << 64n) | action.sequence;
  const logical =
    scope +
    action.kind +
    ":" +
    action.epoch +
    (action.kind === "sample" ? ":" + action.sequence : "") +
    ":";
  const history = await pool.query(
    "SELECT request_id,status,blockhash FROM service_intents WHERE run_id=$1 AND starts_with(request_id,$2) ORDER BY created_at DESC,request_id DESC LIMIT 1",
    [runId, logical],
  );
  const previous = history.rows[0];
  if (previous && !["failed", "expired-unexecuted"].includes(previous.status))
    return { kind: "original" as const, id: String(previous.request_id) };
  const attempt = previous
    ? Number(String(previous.request_id).slice(logical.length)) + 1
    : 0;
  if (!Number.isSafeInteger(attempt) || attempt < 0)
    throw new Error("Invalid funding attempt counter");
  const id = logical + attempt;
  const lifetime = (
    await queue.rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }])
  ).value;
  if (previous?.blockhash === lifetime.blockhash)
    return { kind: "waiting-for-blockhash" as const };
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
    [action.instruction],
    {
      computeUnitLimit: 80_000,
      heapSize: 256 * 1024,
      loadedAccountsDataSizeLimit: 4 * 1024 * 1024,
    },
    action.kind === "sample" ? [reporter] : [],
  );
  const wire = Buffer.from(signed.transaction.serialize()).toString("base64");
  try {
    await queue.put(
      id,
      wire,
      {
        kind: "v03FundingCursor",
        schema: queue.fundingSchema,
        market: marketId,
        account: action.accumulator,
        value: String(cursor),
      },
      null,
      action.kind === "sample" ? action.inputs : undefined,
    );
  } catch (err) {
    if (
      !(err instanceof Error) ||
      err.message !== "Idempotency key has different signed bytes" ||
      !(await queue.get(id))
    )
      throw err;
  }
  return { kind: "original" as const, id };
}
