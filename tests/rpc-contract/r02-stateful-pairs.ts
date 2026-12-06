import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import * as v from "@rivalt/sdk/v03";
import {
  getV03IsolatedDecoder,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import { menuInstruction } from "./r02-stateful.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { Address } from "@solana/kit";

/** Mirror deterministic round trips on independent release/research banks. */
export async function paired(
  x: SettlementHarness,
  position: Address,
  pages: RiskPage[],
  riskCheck: () => Promise<void>,
) {
  const rows = [];
  for (const page of pages)
    if (!(await x.h.read(await riskPageAddress(page)))) await x.prepare(page);
  const snap = async () => ({
    trader: getV03IsolatedDecoder(clearingSchema).decode(
      await x.read(position),
    ),
    makers: await Promise.all(
      x.makers.map(async (m) =>
        getV03IsolatedDecoder(clearingSchema).decode(await x.read(m.position)),
      ),
    ),
    lanes: await Promise.all(
      x.makers.map(async (m) =>
        v.getMakerLaneDecoder().decode(await x.read(m.lane)),
      ),
    ),
    ledger: v.getCashLedgerDecoder().decode(await x.read(x.ledger)),
    physical: await x.token(x.vault),
  });
  for (let cycle = 0; cycle < 8; cycle++) {
    const strict = cycle >= 6,
      lots = strict ? [2, 0, 0] : [1 + (cycle % 2), 1 + ((cycle >> 1) % 2), 0];
    for (const buy of [true, false]) {
      // A sell with strict Best selects the highest bid. Use one nominee for the
      // strict close to match the opened lane and preserve the shared prestate.
      const nominees = strict ? [x.makers[0]] : x.makers;
      const q = lots.reduce((a, b) => a + b);
      const before = await snap(),
        net = buy ? 1000n : 1n;
      const covered = pages.filter(
        (p, i) => i === 0 || nominees.includes(x.makers[i - 1]),
      );
      const research = Boolean(process.env.R02_STATEFUL);
      let ix = await x.order(
        buy,
        BigInt(q),
        net,
        research || strict ? undefined : lots.map(BigInt),
        false,
        covered,
        { nominees },
      );
      if (research && !strict)
        ix = menuInstruction(ix, buy ? 1000n : 1n, [0n, 0n, 0n], [lots]);
      await x.h.send(
        "route paired " + cycle + " " + (buy ? "buy" : "sell"),
        [ix],
        [x.owner],
      );
      const after = await snap(),
        delta = BigInt(buy ? q : -q);
      assert.equal(after.trader.core.q - before.trader.core.q, delta);
      assert.equal(after.trader.cash, before.trader.cash - 1n);
      assert.equal(after.ledger.activeAtoms, before.ledger.activeAtoms - 1n);
      assert.equal(after.ledger.feeAtoms, before.ledger.feeAtoms + 1n);
      assert.equal(after.physical, before.physical);
      assert.equal(after.ledger.settlementAtoms, before.ledger.settlementAtoms);
      const gross = BigInt(lots[0] * 98 + lots[1] * 99);
      if (buy)
        assert.equal(after.trader.core.basis, gross * quoteUnits.perAtom);
      else assert.equal(after.trader.core.basis, 0n);
      await riskCheck();
      rows.push({ cycle, buy, lots, gross, before, after });
    }
  }
  writeFileSync(x.dir + "/paired-states.json", x.serialized(rows));
}
