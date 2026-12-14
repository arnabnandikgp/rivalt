import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import type { Address } from "@solana/kit";
import * as c from "@rivalt/sdk/unified";
import { isolatedFinancialValue, type V03NomineeAccounts } from "@rivalt/sdk";
import { bytes, directory } from "./bank.js";
import { market } from "./market.js";
import { take } from "./takeover.js";
const id = Number(process.env.OL_POOL_ID);
const s = JSON.parse(
  readFileSync(directory + "/ready-" + id + ".json", "utf8"),
) as {
  maker: V03NomineeAccounts;
  owner: Address;
  config: Address;
  margin: Address;
  wallet: Address;
};
const leg = async () =>
  c.getIsolatedDecoder().decode(await bytes(s.maker.position));
const ip = await leg(),
  risk = c.getMarketRiskEntryDecoder().decode(await bytes(market.risk));
assert(ip.core.q < 0n);
const prior = await Promise.all([s.config, s.wallet].map(bytes));
const unit = 10n ** 12n;
const face =
  isolatedFinancialValue(ip, risk).markedEquity -
  ip.core.q * risk.price * 10n ** 6n;
const mark = (face - 3n * unit) / (-ip.core.q * unit);
const equity = face + ip.core.q * mark * unit;
await take({ ...s, ...s.maker }, id, Number(mark));
const flat = await leg();
assert.equal(flat.cash * unit + flat.fundedRemainder, equity);
assert.equal(flat.core.trading + flat.core.funding, 0n);
assert.deepEqual(await Promise.all([s.config, s.wallet].map(bytes)), prior);
