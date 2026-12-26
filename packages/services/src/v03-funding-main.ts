/** Execute one local keeper action. An operator can resume the same run with its original signers. */
import { readFile, stat } from "node:fs/promises";
import { Keypair } from "@solana/web3.js";
import { fundingRound } from "./funding-cohort.js";
import { Rpc } from "../../indexer/src/rpc.js";
import {
  openFundingQueue,
  stageFundingOriginal,
} from "./v03-funding-keeper.js";
const required = (name: string) => {
  const value = process.env[name];
  if (!value) throw new Error("Missing " + name);
  return value;
};
async function signer(path: string) {
  const info = await stat(path);
  if (!info.isFile() || (info.mode & 0o077) !== 0)
    throw new Error("Worker signer must be a private local file");
  return Keypair.fromSecretKey(
    Uint8Array.from(JSON.parse(await readFile(path, "utf8"))),
  );
}
const domain = Number(required("RIVALT_DOMAIN_ID")),
  marketList = (process.env.RIVALT_FUNDING_MARKETS ?? required("RIVALT_MARKET_INDEX")).split(",");
if (!Number.isInteger(domain) || domain < 0 || domain > 65535 ||
    marketList.some(x => !/^(0|[1-9][0-9]*)$/.test(x))) throw new Error("Invalid market or domain");
const phase = process.env.RIVALT_FUNDING_PHASE;
const peer = process.env.RIVALT_FUNDING_PEER;
if ((phase !== undefined || peer !== undefined) &&
    ((phase !== "0" && phase !== "1") || !peer || peer === required("RIVALT_RPC_URL")))
  throw new Error("Specify phase 0 or 1 and a separate observer endpoint");
const genesis = required("RIVALT_EXPECTED_GENESIS");
const queue = await openFundingQueue(
  required("RIVALT_DATABASE_URL"), new Rpc(required("RIVALT_RPC_URL")),
  required("RIVALT_RUN_ID"), domain, genesis,
);
try {
  const payer = await signer(required("RIVALT_PAYER_PATH"));
  const reporter = await signer(required("RIVALT_SIGNER_PATH"));
  const cohort = peer ? { phase: Number(phase) as 0 | 1, peer: new Rpc(peer), genesis } : undefined;
  const step = async (market: number) => {
    const action = await stageFundingOriginal(queue, domain, market, payer, reporter, cohort);
    if (action.kind !== "original") return action;
    await queue.step(action.id);
    return await queue.get(action.id);
  };
  const rows = await fundingRound(marketList.map(Number), step);
  if (rows.some(x => "error" in x)) process.exitCode = 1;
  const output = rows.length === 1 && !("error" in rows[0]) ? rows[0].result : rows;
  console.log(JSON.stringify(output, (_, v) => typeof v === "bigint" ? String(v) : v));
} finally {
  await queue.store.pool.end();
}
