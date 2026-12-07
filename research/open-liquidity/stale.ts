import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import {
  pda,
  key,
  marketAccounts,
} from "../../packages/local-demo/src/chain.js";
import { directory, submit, bytes, ix, rpc } from "./bank.js";
const s = JSON.parse(readFileSync(directory + "/lifecycle-509.json", "utf8"));
const l = c.getMakerLaneDecoder().decode(await bytes(s.lane)),
  mkt = await marketAccounts(0),
  p = (await fixtureKey("open-liquidity-oracle-publisher")).address;
const risk = c.getMarketRiskEntryDecoder().decode(await bytes(mkt.risk));
const deadline = Date.now() + 45000;
while (BigInt(await rpc.call("getSlot")) - risk.publishSlot <= 32n) {
  assert(Date.now() < deadline);
  await new Promise((r) => setTimeout(r, 400));
}
const before = await bytes(l.price);
await submit(
  "stale authenticated mark cannot refresh passive quotation",
  [
    ix(
      p,
      [
        [mkt.risk, 0],
        [mkt.marketState, 0],
        [l.book, 0],
        [l.price, 1],
        [await pda(p, "pl-price", key(l.book)), 0],
        [m.RIVALT_V03_MAKER_PROGRAM_ADDRESS, 0],
      ],
      Buffer.alloc(0),
    ),
  ],
  [],
  "InvalidAccountData",
);
assert.deepEqual(await bytes(l.price), before);
