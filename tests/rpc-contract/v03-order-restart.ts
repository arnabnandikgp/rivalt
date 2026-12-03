/** Resume an existing signed order original in a separate process. */
import { Rpc } from "../../packages/indexer/src/rpc.js";
import { openV03Queue } from "../../packages/services/src/v03-funding-keeper.js";
class Interrupted extends Rpc {
  override async call(method: string, params: unknown[] = []): Promise<any> {
    const result = await super.call(method, params);
    if (method === "sendTransaction") process.exit(73);
    return result;
  }
}
const [mode, id] = process.argv.slice(2);
if (!["interrupt", "recover"].includes(mode) || !id)
  throw Error("Expected an original order request");
const rpc =
  mode === "interrupt"
    ? new Interrupted(process.env.RIVALT_RPC_URL!)
    : new Rpc(process.env.RIVALT_RPC_URL!);
const q = await openV03Queue(
  process.env.RIVALT_DATABASE_URL!,
  rpc,
  "schema6-order-keeper",
  0,
  await rpc.call("getGenesisHash"),
  "v03-orders",
);
try {
  const deadline = Date.now() + 60_000;
  for (;;) {
    await q.step(id);
    if (mode !== "recover") break;
    const original = await q.get(id);
    if (original?.status === "finalized") break;
    if (!original || !["pending","unresolved"].includes(original.status) || Date.now() >= deadline)
      throw Error("Could not finalize the original order: " + (original?.status ?? "missing"));
    await new Promise(r => setTimeout(r, 250));
  }
} finally {
  await q.store.pool.end();
}
