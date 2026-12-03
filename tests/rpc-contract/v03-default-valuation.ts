import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
} from "@rivalt/sdk/v03-preparation";
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { crossPolicyValuation } from "../../packages/indexer/src/v03-cross-candidates.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";

export async function verifyDefaultValuation(c: SettlementHarness) {
  const size = {
    lots: 2n,
    depth: 8n,
    shards: 1,
    collateral: 200n,
    balances: [50n, 17n, 50n] as [bigint, bigint, bigint],
  };
  const btc = await createCounterpartyFixture(c, 10, undefined, size);
  const eth = await createCounterpartyFixture(c, 11, undefined, size);
  const margin = await c.root(c.owner.address, 85);
  const record = await c.rec(margin);
  const { owner, payer, domain, wallet, mint } = c;
  await btc.send(
    "fund cross account with 42 atoms before two fees",
    [
      v.getCreateMarginInstruction({ owner, domain, margin, id: 85, mode: 1 }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: 42n,
      }),
      c.moveDeposit(owner, wallet, margin, 42n),
      v.getPrepareCrossRecordInstruction({ payer, margin, record }),
    ],
    [owner],
  );
  for (const [market, price] of [
    [btc, 250n],
    [eth, 150n],
  ] as const) {
    await market.reprice(price);
    const pages = [
      { market: market.id, side: "short" as const, shard: 0, index: 0n },
    ];
    const ix = await c.order(true, 1n, price + 1n, [1n], true, pages, {
      marketId: market.id,
      nominees: [market.maker],
      crossMargin: margin,
      otherMarkets:
        market === eth ? [{ state: btc.marketState, risk: btc.risk }] : [],
    });
    await c.prepareTable(ix);
    await market.send("open cross at " + price, [ix], [owner]);
  }
  const short = await eth.makeOrder(eth.B, false, 150n, 149n, 1n);
  await c.prepareTable(short);
  await eth.send(
    "open separately funded default evidence",
    [short],
    [eth.B.signer],
  );
  await btc.refresh(200n);
  await eth.refresh(200n);
  const scale = quoteUnits.perAtom;
  const readValuations = async (restricted: boolean) => {
    await c.main.flush();
    const accounts = [
      margin,
      btc.marketState,
      btc.risk,
      eth.marketState,
      eth.risk,
    ];
    const reply = await c.main.rpc.call("getMultipleAccounts", [
      accounts,
      { encoding: "base64", commitment: "finalized" },
    ]);
    const bytes = reply.value.map(
      (row: { owner: string; data: [string, string] }) => {
        assert.equal(row.owner, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
        return Buffer.from(row.data[0], "base64");
      },
    );
    const ma = getV03MarginDecoder(clearingSchema).decode(bytes[0]);
    const markets = [btc, eth].map((m, i) => {
      const risk = getV03MarketRiskEntryDecoder(clearingSchema).decode(bytes[2 + 2 * i]);
      const state = v.getMarketStateDecoder().decode(bytes[1 + 2 * i]);
      assert.deepEqual(
        [risk.marketId, risk.market, state.market, risk.settlementStatus],
        [
          m.id,
          m.input(m.A).market,
          risk.market,
          Number(restricted && m === eth),
        ],
      );
      return { risk, marketRevision: state.revision };
    });
    assert.equal(ma.cash, 40n);
    assert.deepEqual(
      ma.slots.map((s) => [s.market, s.q, s.basis]),
      [
        [btc.id, 1n, 250n * scale],
        [eth.id, 1n, 150n * scale],
      ],
    );
    const scenarios = [10000n, 6000n, 0n].map((r) =>
      crossPolicyValuation(ma, markets, r),
    );
    assert.deepEqual(
      scenarios.map((s) => s.scenarioSurplusBps),
      (restricted ? [20n, 0n, -30n] : [20n, 20n, 20n]).map(
        (x) => x * scale * 10000n,
      ),
    );
    for (const result of scenarios)
      assert.deepEqual(
        [result.normalSurplusBps, result.admission],
        [20n * scale * 10000n, -10n * scale],
      );
    return {
      slot: reply.context.slot,
      margin: bytes[0].toString("hex"),
      scenarios,
    };
  };
  const normal = await readValuations(false);
  const epoch = Buffer.alloc(8);
  epoch.writeBigUInt64LE(1n);
  const evidence = await c.k("default_case", c.e(domain), c.num(eth.id), epoch);
  const ix = v.getRecordDefaultPendingInstruction({
    ...eth.input(eth.B),
    payer,
    evidence,
    position: eth.B.position,
    epoch: 1n,
  });
  await eth.send(
    "record negative isolated equity without modifying the cross hedge",
    [
      {
        ...ix,
        accounts: [
          ...ix.accounts!,
          { address: eth.keys[1], role: AccountRole.READONLY },
        ],
      },
    ],
  );
  const pending = await readValuations(true);
  assert.equal(pending.margin, normal.margin);
  const withdrawal = withWithdrawalAccounts(
    v.getWithdrawInstruction({
      owner,
      domain,
      margin,
      ledger: c.ledger,
      mint,
      vaultAuthority: c.vaultAuthority,
      vault: c.vault,
      wallet,
      amount: 1n,
    }),
    [btc, eth].map((m) => ({ id: m.id, state: m.marketState, risk: m.risk })),
  );
  await eth.send(
    "refuse withdrawal with negative admission equity",
    [withdrawal],
    [owner],
    6012,
  );
  assert.deepEqual((await readValuations(true)).scenarios, pending.scenarios);
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({ normal, pending, evidence, stats: c.main.checks }),
  );
}
