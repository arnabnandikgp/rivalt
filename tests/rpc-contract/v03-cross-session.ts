import { getV03IsolatedDecoder } from "@rivalt/sdk/v03-preparation";
import assert from "node:assert/strict";
import { withCandidateDatabase } from "../../packages/indexer/test/v03-cross-database.js";
import {
  observeCrossCandidate,
  crossCandidatesForMarket,
} from "../../packages/indexer/src/v03-cross-store.js";
import { initializeV03RiskProjection } from "../../packages/indexer/src/v03-risk-projection.js";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import { refreshPortfolioMark } from "./v03-portfolio-freshness.js";
import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
} from "@rivalt/sdk/v03-preparation";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { fundReceiver, type MarketFixture } from "./v03-takeover-fixture.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";

export async function verifyCrossSessions(c: SettlementHarness) {
  assert([5,6,7].includes(clearingSchema));
  const { owner, payer, domain, ledger, mint, wallet } = c;
  const size = {
    lots: 16n,
    depth: 48n,
    shards: 1,
    collateral: 600n,
    balances: [60n, 60n, 70n] as [bigint, bigint, bigint],
  };
  const markets: MarketFixture[] = [];
  const writable = (address: Address) => ({
    address,
    role: AccountRole.WRITABLE,
  });
  const witness = (
    ix: Instruction,
    book: readonly MarketFixture[],
    writes: Address[] = [],
    extra: Address[] = [],
  ): Instruction => ({
    ...ix,
    accounts: [
      ...ix.accounts!,
      ...book.flatMap((m) => [
        { address: m.marketState, role: AccountRole.READONLY },
        {
          address: m.risk,
          role: writes.includes(m.risk)
            ? AccountRole.WRITABLE
            : AccountRole.READONLY,
        },
      ]),
      ...extra.map(writable),
    ],
  });
  for (const id of [10, 11, 12]) {
    const m = await createCounterpartyFixture(c, id, undefined, size);
    await m.reprice(100n);
    await m.relay(m.A, m.B, 100n, false, 1n);
    await m.reprice(105n);
    await m.relay(m.C, m.A, 105n, false, 1n);
    await m.collect(m.B);
    assert.equal(
      v.getSettlementShardDecoder().decode(await c.read(m.settlement))
        .poolSubatoms,
      5n * quoteUnits.perAtom,
    );
    await m.reprice(100n);
    markets.push(m);
  }
  const [btc, eth, sol] = markets;
  const marketRisk = async (m: MarketFixture) =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await c.read(m.risk));
  const account = async (m: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await c.read(m));
  const state = async (s: Address) =>
    v.getPortfolioLiquidationDecoder().decode(await c.read(s));
  const sessionKey = (m: Address, id: bigint) => {
    const bytes = Buffer.alloc(8);
    bytes.writeBigUInt64LE(id);
    return c.k("liq_session", c.e(m), bytes);
  };
  const snapshots = (addr: Address[]) =>
    Promise.all(addr.map((a) => c.h.read(a)));
  const create = async (id: number, amount: bigint) => {
    const margin = await c.root(owner.address, id),
      record = await c.rec(margin);
    await btc.send(
      "fund cross " + id,
      [
        v.getCreateMarginInstruction({ owner, domain, margin, id, mode: 1 }),
        getMintToInstruction({
          mint,
          token: wallet,
          mintAuthority: payer,
          amount,
        }),
        c.moveDeposit(owner, wallet, margin, amount),
        v.getPrepareCrossRecordInstruction({ payer, margin, record }),
      ],
      [owner],
    );
    return margin;
  };
  const buy = async (
    margin: Address,
    m: MarketFixture,
    others: MarketFixture[],
    qty: bigint,
  ) => {
    const ix = await c.order(
      true,
      qty,
      100n * qty + 1n,
      [qty],
      true,
      [{ market: m.id, side: "short", shard: 0, index: 0n }],
      {
        marketId: m.id,
        nominees: [m.maker],
        crossMargin: margin,
        otherMarkets: others.map((o) => ({
          state: o.marketState,
          risk: o.risk,
        })),
      },
    );
    await m.send("buy " + qty + " cross lots", [ix], [owner]);
  };
  const begin = async (
    margin: Address,
    book: MarketFixture[],
    debts: MarketFixture[],
  ) => {
    const sessionId = (await account(margin)).sequence + 1n,
      session = await sessionKey(margin, sessionId);
    const ix = witness(
      v.getBeginCrossLiquidationInstruction({
        payer,
        margin,
        domain,
        session,
        sessionId,
      }),
      book,
      debts.map((m) => m.risk),
    );
    await btc.send("begin permissionless liquidation", [ix]);
    return { domain, margin, session };
  };
  const guard = async (session: Address, margin: Address) => ({
    step: (await state(session)).step,
    marginSequence: (await account(margin)).sequence,
  });
  const rpc = c.main.rpc;
  const slot = await rpc.call("getSlot", [{ commitment: "finalized" }]);
  const block = await rpc.call("getBlock", [
    slot,
    { commitment: "finalized", transactionDetails: "none", rewards: false },
  ]);
  const deployment = {
    genesis: String(await rpc.call("getGenesisHash", [])),
    schema: clearingSchema,
    start: { slot, blockhash: block.blockhash },
  } as const;
  await withCandidateDatabase(initializeV03RiskProjection);
  const observe = async (key: Address) => {
    await c.main.flush();
    return withCandidateDatabase((db) =>
      observeCrossCandidate(db, rpc, deployment, key, 0),
    );
  };
  const scheduled = async (m: MarketFixture) => {
    const r = await marketRisk(m);
    return withCandidateDatabase((db) =>
      crossCandidatesForMarket(db, deployment, r),
    );
  };
  const flat = await create(88, 60n);
  await buy(flat, eth, [], 1n);
  await eth.reprice(105n);
  const sell = await c.order(
    false,
    1n,
    104n,
    [1n],
    true,
    [{ market: eth.id, side: "short", shard: 0, index: 0n }],
    { marketId: eth.id, nominees: [eth.maker], crossMargin: flat },
  );
  await eth.send("retain flat ETH gain on cross account", [sell], [owner]);
  assert.equal((await account(flat)).slots[0].trading, 5n * quoteUnits.perAtom);
  assert.equal((await observe(flat)).kind, "clear");
  await eth.reprice(100n);
  // Reserve a second portfolio before any market is paused.
  const extra = process.env.RIVALT_VENUE_SHOCK === "1" ? await create(90, 26n) : undefined;
  if (extra) {
    await buy(extra, btc, [], 1n);
    await buy(extra, eth, [btc], 1n);
    assert.equal((await account(extra)).cash, 24n);
  }
  const margin = await create(86, 62n);
  await buy(margin, btc, [], 1n);
  await buy(margin, eth, [btc], 1n);
  assert.equal((await account(margin)).cash, 60n);
  assert.equal((await observe(margin)).kind, "clear");
  await btc.refresh(50n);
  await eth.refresh(50n);
  assert((await scheduled(btc)).includes(margin));
  assert.equal((await observe(margin)).kind, "exact-breach");
  const both = [btc, eth],
    case1 = await begin(margin, both, both);
  assert.deepEqual(
    (await state(case1.session)).heldMarkets,
    both.map((m) => m.id),
  );
  assert((await scheduled(eth)).includes(flat));
  const flatReview = await observe(flat);
  assert.equal(flatReview.kind, "policy-review");
  assert(flatReview.normalSurplusBps > 0n);
  const flatId = (await account(flat)).sequence + 1n;
  await eth.send(
    "healthy flat claimant cannot be liquidated at zero recovery",
    [
      witness(
        v.getBeginCrossLiquidationInstruction({
          payer,
          domain,
          margin: flat,
          session: await sessionKey(flat, flatId),
          sessionId: flatId,
        }),
        [eth],
      ),
    ],
    [],
    6039,
  );
  for (const m of both) {
    const r = await marketRisk(m);
    assert.deepEqual(
      [r.settlementStatus, r.crossHolds, r.isolatedDefault],
      [1, 1, false],
    );
    await m.send(
      "refuse pending ordinary payout",
      [m.pay(m.A, 1n)],
      [m.A.signer],
      6020,
    );
  }
  await sol.send(
    "unrelated solvent market pays a closed claim",
    [sol.pay(sol.A, 1n)],
    [sol.A.signer],
  );
  const collect = async (m: MarketFixture, release: boolean, shards = both.map(s => s.settlement)) =>
    witness(
      v.getCollectCrossDebtInstruction({
        ...case1,
        ledger,
        market: m.id,
        ...(await guard(case1.session, margin)),
      }),
      both,
      release ? [m.risk] : [],
      shards,
    );
  const observed = [
    margin,
    case1.session,
    btc.risk,
    eth.risk,
    btc.settlement,
    eth.settlement,
    ledger,
  ];
  const before = await snapshots(observed);
  await eth.send(
    "refuse keeper reordering of shared cash",
    [await collect(eth, false)],
    [],
    6012,
  );
  await btc.send("missing ETH settlement shard rolls back the entire collection", [await collect(btc, true, [btc.settlement])], [], 6027);
  assert.deepEqual(await snapshots(observed), before);
  const first = await collect(btc, true),
    late = eth.pay(eth.A, 1n);
  await eth.send(
    "rollback funded BTC collection on late ETH payout refusal",
    [first, late],
    [eth.A.signer],
    6020,
  );
  assert.deepEqual(await snapshots(observed), before);
  await btc.send("collect BTC debt and release its provisional hold", [first]);
  assert.deepEqual(
    [
      (await account(margin)).cash,
      (await marketRisk(btc)).settlementStatus,
      (await marketRisk(eth)).crossHolds,
    ],
    [0n, 0, 1],
  );
  await btc.send(
    "BTC claimant can draw after committed BTC collection",
    [btc.pay(btc.A, 1n)],
    [btc.A.signer],
  );
  await eth.send("refuse replay of the committed collection step", [first], [], 6042);
  const debtor = await account(margin);
  assert.deepEqual(
    [debtor.cash, debtor.slots.find((s) => s.market === eth.id)!.trading],
    [0n, -40n * quoteUnits.perAtom],
  );
  assert.deepEqual((await state(case1.session)).heldMarkets, [eth.id]);
  assert.deepEqual(
    await Promise.all(
      both.map(
        async (m) =>
          v.getSettlementShardDecoder().decode(await c.read(m.settlement))
            .poolSubatoms,
      ),
    ),
    [54n, 15n].map((n) => n * quoteUnits.perAtom),
  );
  await eth.send(
    "prohibit unpaid ETH payout after attribution",
    [eth.pay(eth.A, 1n)],
    [eth.A.signer],
    6020,
  );

  const cap = await fundReceiver(c, btc, 200, owner, wallet, 10n, 30n, 0n);
  const { layout, market } = btc.input(btc.A);
  await btc.send("prepare committed receiver membership", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout,
      margin: cap.receiver,
      position: cap.receiverPosition,
      record: cap.receiverRecord,
    }),
  ]);
  await btc.reprice(100n);
  const recovering = await create(87, 101n);
  await buy(recovering, btc, [], 10n);
  assert.equal((await observe(recovering)).kind, "clear");
  await btc.refresh(94n);
  assert((await scheduled(btc)).includes(recovering));
  const case2 = await begin(recovering, [btc], []);
  const take = async () =>
    witness(
      v.getLiquidateCrossLegInstruction({
        ...case2,
        market,
        layout,
        ...cap,
        ...(await guard(case2.session, recovering)),
        receiverSequence: v
          .getExecutionRecordDecoder()
          .decode(await c.read(cap.receiverRecord)).sequence,
        maxLots: 1n,
      }),
      [btc],
      [],
      [cap.destKey],
    );
  const step = await take();
  await btc.send("assign one lot to funded receiver", [step]);
  const moved = await account(recovering);
  assert.equal(moved.slots[0].q, 9n);
  assert.equal(
    getV03IsolatedDecoder(clearingSchema).decode(await c.read(cap.receiverPosition)).core.q,
    1n,
  );
  await btc.send("restarted keeper cannot replay old step", [step], [], 6042);
  const withdraw = withWithdrawalAccounts(
    v.getWithdrawInstruction({
      owner,
      domain,
      margin: recovering,
      ledger,
      mint,
      vaultAuthority: c.vaultAuthority,
      vault: c.vault,
      wallet,
      amount: 1n,
    }),
    [{ id: btc.id, state: btc.marketState, risk: btc.risk }],
  );
  await btc.send(
    "refuse withdrawal during active session",
    [withdraw],
    [owner],
    6042,
  );
  assert.equal((await observe(recovering)).kind, "exact-breach");
  await btc.refresh(95n);
  assert((await scheduled(btc)).includes(recovering));
  assert.equal((await observe(recovering)).kind, "clear");
  const beforeStop = await snapshots([
    recovering,
    case2.session,
    cap.receiverPosition,
    cap.receiverRecord,
  ]);
  await btc.send(
    "reject further forced transfer on rebound",
    [await take()],
    [],
    6039,
  );
  assert.deepEqual(
    await snapshots([
      recovering,
      case2.session,
      cap.receiverPosition,
      cap.receiverRecord,
    ]),
    beforeStop,
  );
  await btc.send("finish recovered session", [
    witness(
      v.getFinishCrossLiquidationInstruction({
        ...case2,
        ...(await guard(case2.session, recovering)),
      }),
      [btc],
    ),
  ]);
  assert.equal((await account(recovering)).liquidationSession, 0n);
  await btc.send(
    "withdrawal still needs full funded initial margin",
    [withdraw],
    [owner],
    6012,
  );
  // Two solvent markets share one physical atom when due realized debts are withdrawn.
  // Open the positions through normal signed execution, then realize both dips.
  await btc.reprice(100n);
  const fractional = await create(89, 62n);
  await buy(fractional, btc, [], 1n);
  await buy(fractional, sol, [btc], 1n);
  await btc.refresh(99n, 600_000n);
  await sol.refresh(99n, 500_000n);
  const prepare = v.getCollectLossInstruction({
    ...btc.input(btc.A), signer: payer, margin: fractional, record: await c.rec(fractional),
    readonlyWitnesses: [sol.marketState, sol.risk],
  });
  await btc.send("recognize two open losses below one aggregate atom", [prepare]);
  const unit = quoteUnits.perAtom;
  assert.deepEqual((await account(fractional)).slots.map(s => s.trading), [-4n*unit/10n, -unit/2n]);
  await btc.refresh(100n);
  await sol.refresh(100n);
  const withdrawFraction = (complete: boolean) => withWithdrawalAccounts(v.getWithdrawInstruction({
    owner, domain, margin: fractional, ledger, mint, vaultAuthority: c.vaultAuthority,
    vault: c.vault, wallet, amount: 1n,
  }), [btc, sol].map(m => ({id: m.id, state: m.marketState, risk: m.risk,
      settlement: complete || m === btc ? m.settlement : undefined})));
  const observedFraction = [fractional, ledger, btc.settlement, sol.settlement, c.vault, wallet];
  const previous = await snapshots(observedFraction);
  await btc.send("fractional withdrawal refuses missing final shard", [withdrawFraction(false)], [owner], 6027);
  assert.deepEqual(await snapshots(observedFraction), previous);
  const shard = async (m: MarketFixture) => v.getSettlementShardDecoder().decode(await c.read(m.settlement));
  const beforeShards = await Promise.all([btc, sol].map(shard));
  await btc.send("one funded atom backs two fractional market credits", [withdrawFraction(true)], [owner]);
  const afterShards = await Promise.all([btc, sol].map(shard));
  assert.deepEqual(afterShards.map((s,i) => s.poolSubatoms - beforeShards[i].poolSubatoms), [4n*unit/10n, unit/2n]);
  assert.deepEqual(afterShards.map((s,i) => s.dustSubatoms - beforeShards[i].dustSubatoms), [0n, unit/10n]);
  const after = await account(fractional);
  assert.equal(after.cash, 58n);
  assert.deepEqual(after.slots.map(s => [s.q,s.trading,s.funding]), [[1n,0n,0n],[1n,0n,0n]]);
  let shock;
  if (extra) {
    const markBoth = async (price: bigint) => {
      const bundle: Instruction[] = [];
      for (const m of both) {
        const src = oracle.getLocalMarkDecoder().decode(await c.read(m.feed));
        bundle.push(oracle.getPublishInstruction({ authority: m.reporter, feed: m.feed,
          expected: src.sequence, price: price * 1_000_000n, confidence: 0n }),
          refreshPortfolioMark({ ...m.input(m.A), feed: m.feed }));
      }
      const reporters = [...new Map(both.map(m => [m.reporter.address, m.reporter])).values()];
      // Refresh reads a read-only feed. Both clearing marks still advance together.
      await btc.send("paired publish " + price, [bundle[0]!, bundle[2]!], reporters);
      await btc.send("paired mark " + price, [bundle[1]!, bundle[3]!]);
      for (const m of both) assert.equal((await marketRisk(m)).price, price * 1_000_000n);
    };
    await markBoth(90n);
    const late = await begin(extra, both, []);
    const stages: object[] = [];
    const checkpoint = async (name: string) => {
      const p = await account(extra), s = await state(late.session), l = await btc.cl();
      const risks = await Promise.all(both.map(marketRisk));
      const pools = await Promise.all(both.map(shard));
      const vault = await c.token(c.vault);
      assert.equal(vault - l.activeAtoms - l.feeAtoms - l.settlementAtoms, 7n);
      stages.push({ name, cash: p.cash, step: s.step, held: s.heldMarkets,
        lots: p.slots.map(x => x.q), trading: p.slots.map(x => x.trading),
        holds: risks.map(r => r.crossHolds), isolated: risks.map(r => r.isolatedDefault),
        status: risks.map(r => r.settlementStatus), epochs: risks.map(r => r.defaultEpoch),
        pools: pools.map(x => x.poolSubatoms), vault, active: l.activeAtoms, settled: l.settlementAtoms });
    };
    await checkpoint("maintenance");
    const record = async () => witness(v.getRecordCrossDeficitInstruction({
      ...late, ...(await guard(late.session, extra)) }), both, both.map(m => m.risk));
    await btc.send("no deficit at positive equity", [await record()], [], 6033);
    await markBoth(30n);
    const collectBoth = async () => witness(v.getCollectCrossDebtInstruction({
      ...late, ledger, market: btc.id, ...(await guard(late.session, extra)) }),
      both, both.map(m => m.risk), both.map(m => m.settlement));
    await btc.send("record new debts first", [await collectBoth()], [], 6043);
    const ix = await record();
    await btc.send("record both new debtor markets", [ix]);
    await btc.send("old deficit step", [ix], [], 6042);
    await checkpoint("recorded");
    const epoch = (await marketRisk(btc)).defaultEpoch;
    const bytes = Buffer.alloc(8);
    bytes.writeBigUInt64LE(epoch);
    const evidence = await c.k("default_case", c.e(domain), c.num(btc.id), bytes);
    const observeIsolated = v.getRecordDefaultPendingInstruction({
      ...btc.input(btc.C), payer, position: btc.C.position, evidence, epoch });
    await btc.send("isolated joins the same BTC epoch", [{ ...observeIsolated,
      accounts: [...observeIsolated.accounts!, { address: btc.keys[2], role: AccountRole.READONLY }] }]);
    await checkpoint("overlap");
    await btc.send("supply exactly the remaining cross shortfall", [
      getMintToInstruction({ mint, token: wallet, mintAuthority: payer, amount: 116n }),
      c.moveDeposit(owner, wallet, extra, 116n)], [owner]);
    await checkpoint("funded");
    await btc.send("clear only the new cross obligations", [await collectBoth()]);
    await checkpoint("cleared");
    assert.deepEqual((await state(late.session)).heldMarkets, []);
    assert.equal((await marketRisk(btc)).defaultEpoch, epoch);
    for (const m of both) {
      assert.equal((await marketRisk(m)).settlementStatus, 1);
      await m.send("other hold remains " + m.id, [m.pay(m.A, 1n)], [m.A.signer], 6020);
    }
    await sol.send("healthy book still pays", [sol.pay(sol.A, 1n)], [sol.A.signer]);
    shock = { ...late, stages };
  }
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({
      stats: c.main.checks,
      unresolved: case1,
      shock,
      recovered: case2,
      btc: btc.id,
      eth: eth.id,
    }),
  );
}
