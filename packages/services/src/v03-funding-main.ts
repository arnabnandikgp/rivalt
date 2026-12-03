/** Execute one local keeper action. An operator can resume the same run with its original signers. */
import { readFile, stat } from "node:fs/promises";
import { Keypair } from "@solana/web3.js";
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
  market = Number(required("RIVALT_MARKET_INDEX"));
if (
  !Number.isInteger(domain) ||
  domain < 0 ||
  domain > 65535 ||
  !Number.isInteger(market) ||
  market < 0 ||
  market > 0xffffffff
)
  throw new Error("Invalid funding domain or market ID");
const queue = await openFundingQueue(
  required("RIVALT_DATABASE_URL"),
  new Rpc(required("RIVALT_RPC_URL")),
  required("RIVALT_RUN_ID"),
  domain,
  required("RIVALT_EXPECTED_GENESIS"),
);
try {
  const action = await stageFundingOriginal(
    queue,
    domain,
    market,
    await signer(required("RIVALT_PAYER_PATH")),
    await signer(required("RIVALT_SIGNER_PATH")),
  );
  if (action.kind === "original") {
    await queue.step(action.id);
    console.log(JSON.stringify(await queue.get(action.id)));
  } else
    console.log(
      JSON.stringify(action, (_, v) => (typeof v === "bigint" ? String(v) : v)),
    );
} finally {
  await queue.store.pool.end();
}
