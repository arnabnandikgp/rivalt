// A second authorized test reporter uses the stock SDK and complete canonical universe.
// Poll only the designated ETH fixture to avoid serial delays behind unrelated BTC work.
import { createHash } from "node:crypto";
import { Keypair } from "@solana/web3.js";

import * as c from "@rivalt/sdk/unified";
import { nextV03FundingAction } from "@rivalt/sdk";
import { rpc, submit, bytes, account as get } from "./bank.js";
import {
  account,
  shard,
  u32,
  key,
} from "../../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../harness.js";
const v = await (await fetch("http://127.0.0.1:18124/config")).json(),
  market = v.markets[1],
  id = 1;
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const reporter = await fixtureKey("pl-funding-reporter");
const role = await account(
  "role",
  shard,
  u32(id),
  Uint8Array.of(1),
  key(reporter.address),
);
if (!(await get(role)))
  await submit(
    "approve independent ETH test reporter",
    [
      c.getGrantRoleInstruction({
        governance,
        protocol: await account("cfg"),
        market: market.market,
        domain: v.domain,
        role,
        tag: 1,
        key: reporter.address,
        expiry: 4000000000n,
      }),
    ],
    [governance],
  );
const start = c
  .getMarketRiskEntryDecoder()
  .decode(await bytes(market.risk)).fundingIndex;
const end = Date.now() + 240000;
for (;;) {
  const r = c.getMarketRiskEntryDecoder().decode(await bytes(market.risk));
  if (!process.env.OL_KEEP_REPORTING && r.fundingIndex !== start) {
    console.log("funding advanced", start, r.fundingIndex);
    break;
  }
  if (Date.now() > end) {
    if (r.fundingIndex === start)
      throw Error("funding coverage did not recover");
    break;
  }
  const a = await nextV03FundingAction(rpc, 0, id, reporter, 7);
  if (a.kind === "finalize" || a.kind === "sample") {
    try {
      await submit(
        "isolated funding " + a.kind + " epoch " + a.epoch,
        [a.instruction],
        a.kind === "sample" ? [reporter] : [],
      );
    } catch (e) {
      if (!/Custom.*60(19|29|30|31|32)/.test(String(e))) throw e;
    }
  }
  await new Promise((resolve) => setTimeout(resolve, 180));
}
