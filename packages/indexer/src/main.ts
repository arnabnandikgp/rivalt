import pg from "pg";
import { Rpc, integer } from "./rpc.js";
import { readFinalizedBlock } from "./finalized-block.js";
import {
  initializeV03RiskProjection,
  projectV03RiskBlock,
  v03RiskNamespace,
} from "./v03-risk-projection.js";

function required(name: string) {
  const value = process.env[name];
  if (!value) throw Error("Missing " + name);
  return value;
}
const rpc = new Rpc(required("RIVALT_RPC_URL"));
const genesis = required("RIVALT_EXPECTED_GENESIS");
if ((await rpc.call("getGenesisHash")) !== genesis)
  throw Error("Unexpected genesis");
const slot = integer(Number(required("RIVALT_START_SLOT")));
const start = { slot, blockhash: required("RIVALT_START_BLOCKHASH") };
const anchor = await readFinalizedBlock(rpc, slot, 1);
if (anchor.blockhash !== start.blockhash)
  throw Error("Unexpected starting block");
const selected = process.env.RIVALT_CLEARING_SCHEMA ?? "6";
if (selected !== "6" && selected !== "7") throw Error("Unsupported clearing deployment");
const schema:6|7=selected==="7"?7:6;
const deployment = { genesis, schema, start };
const db = new pg.Client({ connectionString: required("RIVALT_DATABASE_URL") });
await db.connect();
try {
  await initializeV03RiskProjection(db);
  const { rows } = await db.query(
    "SELECT MAX(slot) AS slot FROM v03_risk_blocks WHERE deployment=$1",
    [v03RiskNamespace(deployment)],
  );
  const head = integer(
    await rpc.call("getSlot", [{ commitment: "finalized" }]),
  );
  let next = integer(Number(rows[0].slot ?? start.slot)) + 1;
  while (next <= head) {
    const end = Math.min(head, next + 255);
    const slots: number[] = await rpc.call("getBlocks", [
      next,
      end,
      { commitment: "finalized" },
    ]);
    for (const slot of slots)
      await projectV03RiskBlock(
        db,
        deployment,
        await readFinalizedBlock(rpc, integer(slot), 1),
      );
    next = end + 1;
  }
  // A successful scan must actually reach the captured bank, even if RPC omits a whole trailing range.
  if (head > start.slot && head >= Number(rows[0].slot ?? start.slot)) {
    const { rowCount } = await db.query(
      "SELECT 1 FROM v03_risk_blocks WHERE deployment=$1 AND slot=$2",
      [v03RiskNamespace(deployment), head],
    );
    if (rowCount !== 1) throw Error("Incomplete finalized range");
  }
  console.log("Finalized risk projection caught up through slot", head);
} finally {
  await db.end();
}
