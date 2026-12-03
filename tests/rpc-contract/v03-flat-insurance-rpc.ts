/** Three real closed isolated positions compete for a bounded insurance fund. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { getMintToInstruction } from "@solana-program/token";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
  isolatedPositionShard,
  riskDirectoryPath,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import { refreshPortfolioMark } from "./v03-portfolio-freshness.js";
import { fixtureKey } from "./harness.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyFlatInsurance(c: SettlementHarness) {
  const {
    h,
    read,
    k,
    num,
    zero,
    e,
    pda,
    owner,
    domain,
    governance,
    protocol,
    payer,
    mint,
    ledger,
    vault,
    vaultAuthority,
    token,
    wallet,
    main,
    dir,
    serialized,
  } = c;
  const units = quoteUnits.perAtom,
    mid = num(1);
  const explicitRecovery = process.env.RIVALT_V03_ADL_FLAT === "1";
  const rollover = process.env.RIVALT_V03_INSURANCE_ROLLOVER === "1";
  const funding = rollover ? await k("fund", mid) : undefined;
  const market = await k("market", mid),
    marketState = await k("mstate", mid),
    risk = await k("risk_snap", zero, mid),
    layout = await k("risk_layout", mid),
    settlement = await k("settle", mid, zero),
    insurance = await k("ins", mid),
    insuranceAuthority = await k("ins_auth", mid),
    insuranceVault = await k("ins_vault", mid, e(mint)),
    journal = await k("ins_journal", e(domain), mid, zero);
  const epoch = 1n,
    word = Buffer.alloc(8);
  word.writeBigUInt64LE(epoch);
  const evidence = await k("default_case", e(domain), mid, word);
  const send = (
    label: string,
    ix: Instruction[],
    signers: Keypair[] = [],
    err?: ExpectedInstructionError,
  ) => h.send("portfolio insured default " + label, ix, signers, err);
  const base = c.makers[1],
    pos = await k("iso", e(base.margin), mid, zero),
    book = await pda(base.producer, "book", e(base.signer.address), e(pos));
  const maker = {
    ...base,
    position: pos,
    book,
    price: await pda(base.producer, "price", e(book)),
    record: await c.rec(pos),
    lane: await k("maker_cap", num(base.id), mid, zero),
    shard: await isolatedPositionShard(pos, 1, 16, clearingSchema),
  };
  const pages: RiskPage[] = [
    { market: 1, shard: maker.shard, side: "short", index: 0n },
    { market: 1, shard: maker.shard, side: "long", index: -1n },
  ];
  const ensure = async (page: RiskPage) => {
    const pk = await riskPageAddress(page);
    if (!(await h.read(pk))) {
      for (const node of await riskDirectoryPath(page))
        if (await h.read(node.address)) c.dirs.add(node.address);
      await c.prepare(page);
    }
    return pk;
  };
  for (const page of pages) await ensure(page);
  const reporter = await fixtureKey("timed-mark-reporter"),
    feed = await pda(
      oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
      "mark",
      e(reporter.address),
      mid,
    );
  const mark = async (price: bigint) => {
    const previous = oracle.getLocalMarkDecoder().decode(await read(feed));
    await send(
      "publish " + price,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: previous.sequence,
          price,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await send("verify " + price, [
      refreshPortfolioMark({
        domain,
        funding,
        market,
        marketState,
        risk,
        feed,
      }),
    ]);
  };
  const quote = async (price: bigint) =>
    send(
      "quote " + price,
      [
        c.publish(
          maker,
          m.getPriceDecoder().decode(await read(maker.price)).sequence,
          price,
        ),
      ],
      [maker.signer],
    );
  const input = { domain, market, marketState, risk, layout, ledger };
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const cash = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  const insured = async () =>
    v.getMarketInsuranceDecoder().decode(await read(insurance));
  const bookState = async () =>
    v.getInsuranceJournalDecoder().decode(await read(journal));
  const getPos = async (pk: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(pk));
  await send(
    "configure two-atom gross funding epoch budget",
    [
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: 2n,
      }),
    ],
    [governance],
  );
  await send("mint collateral to depositor's local test wallet", [
    getMintToInstruction({
      mint,
      token: wallet,
      mintAuthority: payer,
      amount: 113n,
    }),
  ]);
  await send(
    "fund source with 20 designated insurance atoms",
    [
      v.getTopUpInsuranceInstruction({
        funder: owner,
        domain,
        market,
        mint,
        insuranceAuthority,
        insuranceVault,
        insurance,
        source: wallet,
        amount: 20n,
      }),
    ],
    [owner],
  );
  const actors = [];
  for (const id of [38, 39, 40]) {
    const margin = await c.root(owner.address, id),
      position = await k("iso", e(margin), mid, zero),
      record = await c.rec(position),
      shard = await isolatedPositionShard(position, 1, 16, clearingSchema),
      page: RiskPage = { market: 1, shard, side: "short", index: 0n };
    const pageKey = await ensure(page);
    await send(
      "fund isolated account " + id,
      [
        v.getCreateMarginInstruction({ owner, domain, margin, id, mode: 0 }),
        v.getCreateIsolatedPositionInstruction({
          owner,
          margin,
          position,
          market,
          subId: 0,
        }),
        c.moveDeposit(owner, wallet, margin, 31n),
        v.getMoveIsolatedCashInstruction({
          owner,
          margin,
          position,
          amount: 31n,
          toPosition: true,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin,
          position,
          record,
        }),
      ],
      [owner],
    );
    actors.push({ margin, position, record, page, pageKey });
  }
  type Actor = (typeof actors)[number];
  const trade = async (actor: Actor, buy: boolean, price: bigint) => {
    const ix = await c.order(
      buy,
      1n,
      price + (buy ? 1n : -1n),
      [1n],
      false,
      [actor.page, ...pages],
      {
        marketId: 1,
        isolatedMargin: actor.margin,
        isolatedPosition: actor.position,
        nominees: [maker],
      },
    );
    await c.prepareTable(ix);
    await send(
      (buy ? "close" : "open") + " actual short " + actor.margin,
      [ix],
      [owner],
    );
  };
  const collect = (actor: Actor, open: boolean) => {
    const ix = v.getCollectLossInstruction({
      ...input,
      signer: payer,
      margin: actor.margin,
      record: actor.record,
    });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        ...[actor.position, ...(open ? [actor.pageKey] : [settlement])].map(
          (address) => ({ address, role: AccountRole.WRITABLE }),
        ),
      ],
    };
  };
  const insure = async (
    actor: Actor,
    source: Address = insuranceVault,
    offset = 0n,
  ) => {
    const ip = await getPos(actor.position),
      r = v.getExecutionRecordDecoder().decode(await read(actor.record));
    return v.getInsureFlatDefaultInstruction({
      ...input,
      ...actor,
      insurance,
      insuranceAuthority,
      insuranceVault: source,
      mint,
      vault,
      vaultAuthority,
      settlement,
      journal,
      evidence,
      epoch,
      generation: ip.core.generation + offset,
      recordSequence: r.sequence,
    });
  };
  await mark(100_000_000n);
  await quote(100n);
  for (const a of actors) await trade(a, false, 100n);
  await mark(100_600_000n);
  for (const a of actors) {
    await send("recognize six tenths of open loss", [collect(a, true)]);
    const release = withWithdrawalAccounts(
      v.getReleasePositionCashInstruction({
        owner,
        domain,
        margin: a.margin,
        position: a.position,
        layout,
        record: a.record,
        ledger,
        amount: 1n,
      }),
      [{ id: 1, state: marketState, risk, settlement }],
      [a.pageKey],
    );
    await send(
      "release one atom after fractional realized debt collection",
      [release],
      [owner],
    );
    const ip = await getPos(a.position);
    assert.deepEqual(
      [ip.cash, ip.core.q, ip.core.trading, ip.core.basis],
      [28n, -1n, 0n, (-1006n * units) / 10n],
    );
  }
  await mark(129_000_000n);
  await quote(128n);
  for (const a of actors) {
    await trade(a, true, 128n);
    const ip = await getPos(a.position);
    assert.deepEqual(
      [ip.core.q, ip.cash, ip.core.trading],
      [0n, 27n, (-274n * units) / 10n],
    );
  }
  // Keep both counterparties' pre-default positions in the real clearing book.
  const reductions = process.env.RIVALT_V03_RESTRICTED_REDUCTIONS === "1";
  const openCross = async (id: number, atoms: bigint) => {
    const account = await c.root(owner.address, id);
    await send(
      "fund restricted-reduction account " + id,
      [
        v.getCreateMarginInstruction({
          owner,
          domain,
          margin: account,
          id,
          mode: 1,
        }),
        c.moveDeposit(owner, wallet, account, atoms),
        v.getPrepareCrossRecordInstruction({
          payer,
          margin: account,
          record: await c.rec(account),
        }),
      ],
      [owner],
    );
    return account;
  };
  const crossFill = async (
    account: Address,
    buy: boolean,
    lots: bigint,
    price: bigint,
    label: string,
    error?: number,
    best = false,
  ) => {
    const ix = await c.order(
      buy,
      lots,
      price * lots + (buy ? 1n : -1n),
      best ? undefined : [lots],
      true,
      pages,
      {
        marketId: 1,
        crossMargin: account,
        nominees: [maker],
      },
    );
    await c.prepareTable(ix);
    const watched = [
      account,
      await c.rec(account),
      maker.position,
      maker.record,
      maker.lane,
      ledger,
      settlement,
      risk,
      ...(await Promise.all(pages.map(riskPageAddress))),
    ];
    const before = error ? await Promise.all(watched.map(read)) : undefined;
    await send(label, [ix], [owner], error);
    if (before)
      assert.deepEqual(await Promise.all(watched.map(read)), before, label);
  };
  let full: Address | undefined, thin: Address | undefined;
  if (reductions) {
    await send("mint actual capital for two closing portfolios", [
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: 103n,
      }),
    ]);
    full = await openCross(41, 101n);
    thin = await openCross(42, 2n);
    await mark(100_000_000n);
    await quote(100n);
    await crossFill(
      full,
      true,
      1n,
      100n,
      "open fully funded long before restriction",
    );
    await mark(1_000_000n);
    await quote(1n);
    await crossFill(
      thin,
      true,
      2n,
      1n,
      "open two small lots before restriction",
    );
  }
  const first = actors[0];
  await send("commit verified flat default gate", [
    v.getRecordDefaultPendingInstruction({
      ...input,
      payer,
      margin: first.margin,
      position: first.position,
      record: first.record,
      evidence,
      epoch,
    }),
  ]);
  if(explicitRecovery){
    const role=await k("role",zero,mid,Uint8Array.of(2),e(owner.address));
    await send("grant market guardian for flat recovery",[v.getGrantRoleInstruction({governance,protocol,domain,market,role,tag:2,key:owner.address,expiry:4_000_000_000n})],[governance]);
    const authorization=await k("adl_auth",e(evidence),e(role),word);
    const source={...input,domain,market,marketState,risk,layout,role,evidence,guardian:owner,margin:first.margin,position:first.position,record:first.record};
    const bytes=await read(first.position);
    const prior=getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
    const empty=v.getDefaultCaseDecoder().decode(await read(evidence));
    assert.equal(empty.q,0n);
    assert(empty.deficit>0n);
    await send("flat verified debt has no base for emergency ADL",[v.getAuthorizeEmergencyAdlInstruction({...source,authorization,nonce:1n,keeper:payer.address,expiresAt:3_999_999_999n,reportDigest:new Uint8Array(32).fill(1),namedBackstop:null})],[owner],6034);
    assert.equal(await h.read(authorization),null);
    await send("explicit scoped recovery of verified flat debt",[v.getEnterDefaultRecoveryInstruction(source)],[owner]);
    const next=getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
    assert.deepEqual([next.settlementStatus,next.defaultEpoch,next.riskPolicyVersion],[2,prior.defaultEpoch,prior.riskPolicyVersion+1n]);
    assert.deepEqual(await read(first.position),bytes);
  }
  if (full && thin) {
    const portfolio = async (key: Address) =>
      getV03MarginDecoder(clearingSchema).decode(await read(key));
    await mark(100_000_000n);
    await quote(94n);
    const prior = await portfolio(full),
      priorMaker = await getPos(maker.position);
    assert.deepEqual(
      [prior.cash, prior.slots[0].q, prior.slots[0].basis],
      [100n, 1n, 100n * units],
    );
    await crossFill(
      full,
      true,
      1n,
      94n,
      "reject increased exposure during default",
      6020,
    );
    await crossFill(
      full,
      false,
      2n,
      94n,
      "reject a reversal during default",
      6020,
    );
    await crossFill(
      full,
      false,
      1n,
      94n,
      "fully funded restricted close at 94",
    );
    const closed = await portfolio(full),
      closer = await getPos(maker.position);
    assert.deepEqual(
      [closed.cash, closed.slots[0].q, closed.slots[0].trading],
      [99n, 0n, -6n * units],
    );
    assert.equal(closer.core.q, priorMaker.core.q + 1n);
    assert.equal(closer.cash, priorMaker.cash);
    await mark(10_000_000n);
    await quote(12n);
    await crossFill(
      thin,
      false,
      1n,
      12n,
      "reject below-IM reduction worsening default-aware health",
      6026,
    );
    await mark(30_000_000n);
    await quote(30n);
    await crossFill(
      thin,
      false,
      1n,
      30n,
      "accept below-IM reduction improving both valuations",
      undefined,
      true,
    );
    const after = await portfolio(thin);
    assert.deepEqual(
      [
        after.cash,
        after.slots[0].q,
        after.slots[0].basis,
        after.slots[0].trading,
      ],
      [0n, 1n, units, 29n * units],
    );
    assert.equal(
      getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk)).settlementStatus,
      explicitRecovery ? 2 : 1,
    );
    writeFileSync(
      dir + "/restricted-reductions.json",
      serialized({
        full,
        thin,
        maker: maker.position,
        closed: closed.slots[0],
        remaining: after.slots[0],
      }),
    );
  }
  await send(
    "residual cash must be collected before the draw",
    [await insure(first)],
    [],
    6012,
  );
  for (const a of actors) {
    await send("exhaust isolated cash before insurance", [collect(a, false)]);
    const ip = await getPos(a.position);
    assert.deepEqual(
      [ip.core.q, ip.cash, ip.core.trading],
      [0n, 0n, (-4n * units) / 10n],
    );
  }
  const start = {
    pool: await pool(),
    cash: await cash(),
    fund: await insured(),
    vault: await token(vault),
    source: await token(insuranceVault),
  };
  const keys = [
    ...actors.flatMap((a) => [a.position, a.margin, a.record]),
    journal,
    ledger,
    settlement,
    vault,
    insurance,
    insuranceVault,
    risk,
    evidence,
  ];
  const snap = () => Promise.all(keys.map(read));
  const stale = await insure(first);
  const before = await snap();
  const wrongSource = await k("ins_vault", num(0), e(mint));
  const otherBalance = await token(wrongSource);
  await send(
    "reject another market's insurance vault",
    [await insure(first, wrongSource)],
    [],
    "InvalidSeeds",
  );
  assert.equal(await token(wrongSource), otherBalance);
  assert.deepEqual(await snap(), before);
  await send(
    "reject stale position generation",
    [await insure(first, insuranceVault, 1n)],
    [],
    6023,
  );
  assert.deepEqual(await snap(), before);
  await send(
    "late replay rolls back the token draw and debt writeoff",
    [stale, stale],
    [],
    6023,
  );
  assert.deepEqual(await snap(), before);
  const states = [];
  const journalBytes = (await read(journal)).length;
  const journalRent = await h.rent(journalBytes);
  for (const [i, a] of actors.slice(0, 2).entries()) {
    const n = BigInt(i + 1);
    const priorPosition = await getPos(a.position),
      priorPool = await pool(),
      priorBook = await bookState();
    await send("fully insure closed debtor " + n, [await insure(a)]);
    const j = await bookState(),
      sb = await pool(),
      cl = await cash(),
      fund = await insured(),
      ip = await getPos(a.position);
    assert.deepEqual(
      [
        j.drawnTotal,
        j.refundedTotal,
        j.grossDrawn,
        j.refundUnits,
        j.writtenOffUnits,
      ],
      [
        n,
        n - 1n,
        n,
        ((i === 0 ? 6n : 2n) * units) / 10n,
        (n * 4n * units) / 10n,
      ],
    );
    assert.deepEqual(
      [ip.core.q, ip.core.trading, ip.core.funding, ip.cash],
      [0n, 0n, 0n, 0n],
    );
    assert.deepEqual(
      [
        sb.poolSubatoms - start.pool.poolSubatoms,
        sb.dustSubatoms,
        cl.settlementAtoms - start.cash.settlementAtoms,
        cl.activeAtoms,
        cl.feeAtoms,
      ],
      [
        (n * 4n * units) / 10n,
        start.pool.dustSubatoms,
        1n,
        start.cash.activeAtoms,
        start.cash.feeAtoms,
      ],
    );
    assert.deepEqual(
      [await token(vault), await token(insuranceVault), fund.funded],
      [start.vault + 1n, start.source - 1n, start.fund.funded - 1n],
    );
    assert.equal(
      getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk)).settlementStatus,
      explicitRecovery ? 2 : 1,
    );
    const claimChange =
      ip.core.trading +
      ip.core.funding -
      priorPosition.core.trading -
      priorPosition.core.funding;
    const resourceChange =
      sb.poolSubatoms +
      j.refundUnits -
      priorPool.poolSubatoms -
      priorBook.refundUnits;
    const journalChange =
      (j.drawnTotal -
        priorBook.drawnTotal -
        (j.refundedTotal - priorBook.refundedTotal)) *
        units -
      (j.writtenOffUnits - priorBook.writtenOffUnits);
    assert.equal(ip.core.q, priorPosition.core.q);
    assert.equal(claimChange + journalChange, resourceChange);
    assert.equal(
      (await token(insuranceVault)) - fund.funded,
      start.source - start.fund.funded,
    );
    assert.equal(
      (await token(vault)) - cl.activeAtoms - cl.feeAtoms - cl.settlementAtoms,
      start.vault -
        start.cash.activeAtoms -
        start.cash.feeAtoms -
        start.cash.settlementAtoms,
    );
    states.push({
      position: a.position,
      source: await token(insuranceVault),
      custody: await token(vault),
      journal: j,
      available: sb.poolSubatoms,
      sequence: v.getExecutionRecordDecoder().decode(await read(a.record))
        .sequence,
    });
  }
  const after = await snap();
  await send(
    "gross cap refuses third despite returned token",
    [await insure(actors[2])],
    [],
    6037,
  );
  assert.deepEqual(await snap(), after);
  await send(
    "consumed debt cannot be insured again",
    [await insure(first)],
    [],
    6033,
  );
  assert.deepEqual(await snap(), after);
  if (funding) {
    const riskState = async () =>
      getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
    const previous = await riskState();
    assert.equal(previous.fundingEpoch, 0n);
    // Move only the local runtime clock. The actual on-chain instruction must finalize the epoch.
    await main.flush();
    await main.rpc.call("surfnet_timeTravel", [
      {
        absoluteTimestamp: Number(previous.nextFundingTime + 121n) * 1000,
      },
    ]);
    await mark(previous.price);
    const atBoundary = await snap();
    const third = actors[2];
    await send(
      "elapsed hour alone cannot renew insurance",
      [await insure(third)],
      [],
      6019,
    );
    assert.deepEqual(await snap(), atBoundary);
    const finalize = v.getFinalizeFundingInstruction({
      domain,
      market,
      risk,
      funding,
      accumulator: await k("fund_acc", mid),
      epoch: 0n,
    });
    await send(
      "rolled-back finalization leaves cap exhausted",
      [finalize, finalize],
      [],
      6031,
    );
    assert.deepEqual(await snap(), atBoundary);
    await send("finalize uncovered market funding epoch after grace", [
      finalize,
    ]);
    const fresh = await riskState();
    assert.deepEqual(
      [
        fresh.fundingEpoch,
        fresh.fundingIndex,
        fresh.settlementStatus,
        fresh.defaultEpoch,
      ],
      [1n, previous.fundingIndex, explicitRecovery ? 2 : 1, epoch],
    );
    assert.equal((await bookState()).grossDrawn, 2n);
    await send("fully insure third debtor after finalized funding rollover", [
      await insure(third),
    ]);
    const j = await bookState(),
      sb = await pool(),
      fund = await insured();
    assert.deepEqual(
      [
        j.fundingEpoch,
        j.grossDrawn,
        j.drawnTotal,
        j.refundedTotal,
        j.refundUnits,
        j.writtenOffUnits,
      ],
      [1n, 1n, 3n, 1n, (8n * units) / 10n, (12n * units) / 10n],
    );
    assert.deepEqual(
      [
        sb.poolSubatoms - start.pool.poolSubatoms,
        sb.dustSubatoms,
        await token(vault),
        await token(insuranceVault),
        fund.funded,
      ],
      [
        (12n * units) / 10n,
        start.pool.dustSubatoms,
        start.vault + 2n,
        start.source - 2n,
        start.fund.funded - 2n,
      ],
    );
    const finalPosition = await getPos(third.position);
    assert.deepEqual(
      [
        finalPosition.cash,
        finalPosition.core.trading,
        finalPosition.core.funding,
      ],
      [0n, 0n, 0n],
    );
    states.push({
      position: third.position,
      source: await token(insuranceVault),
      custody: await token(vault),
      journal: j,
      available: sb.poolSubatoms,
      sequence: v.getExecutionRecordDecoder().decode(await read(third.record))
        .sequence,
    });
  }
  await main.flush();
  writeFileSync(
    dir + "/summary.json",
    serialized({
      stats: main.checks,
      market: 1,
      rollover,
      start,
      states,
      journalBytes,
      journalRent,
      positions: actors.map((a) => a.position),
    }),
  );
}
