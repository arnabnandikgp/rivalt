import { effectiveMarketFees } from "../../packages/sdk/src/unified-balances.js";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getV03MarginDecoder, getV03IsolatedDecoder } from "@rivalt/sdk/v03-preparation";
/** Signed T06 with three independent trader wallets and a separately collateralized neutral maker. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  getMintToInstruction,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  buildV03ProfitPayment,
  buildV03SettleAndWithdraw,
} from "@rivalt/sdk/v03-execution";
import {
  riskPageAddress,
  isolatedPositionShard,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { refreshPortfolioMark } from "./v03-portfolio-freshness.js";
import { fixtureKey } from "./harness.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

const lots = 100_000n,
  usd = 1_000_000n,
  collateral = 2000n * usd,
  width = 1_000_000_000_000n;
const scale = quoteUnits.perAtom;
const sum = (values: bigint[]) => values.reduce((a, b) => a + b, 0n);
const signed128 = (b: Buffer, start: number) =>
  b.readBigUInt64LE(start) + (b.readBigInt64LE(start + 8) << 64n);

export async function createCounterpartyFixture(
  c: SettlementHarness,
  id: number,
  allocatedTarget?: bigint,
  bookSize?: {
    lots: bigint;
    tickWidth?: bigint;
    shards?: number;
    funding?: boolean;
    depth: bigint;
    collateral: bigint;
    balances: [bigint, bigint, bigint];
  },
) {
  const {
    h,
    read,
    root,
    k,
    num,
    zero,
    e,
    pda,
    domain,
    ledger,
    payer,
    mint,
    vault,
    vaultAuthority,
    makers,
    order,
    prepare,
    moveDeposit,
    token,
    rec,
    main,
    dir,
    serialized,
    governance,
    protocol,
  } = c;
  const shardCount = bookSize?.shards ?? 16;
  const bookLots = bookSize?.lots ?? lots;
  const bookCollateral = bookSize?.collateral ?? collateral;
  const bytes = num(id),
    market = await k("market", bytes),
    marketState = await k("mstate", bytes),
    risk = await k("risk_snap", zero, bytes),
    layout = await k("risk_layout", bytes),
    budget = await k("exposure_cap", bytes, zero),
    fees = await k("fee", bytes, zero),
    settlement = await k("settle", bytes, zero),
    insurance = await k("ins", bytes),
    insuranceAuthority = await k("ins_auth", bytes),
    insuranceVault = await k("ins_vault", bytes, e(mint));
  const base = makers[0],
    mp = await k("iso", e(base.margin), bytes, zero),
    book = await pda(base.producer, "book", e(base.signer.address), e(mp)),
    maker = {
      ...base,
      position: mp,
      book,
      price: await pda(base.producer, "price", e(book)),
      record: await rec(mp),
      lane: await k("maker_cap", num(base.id), bytes, zero),
      shard: await isolatedPositionShard(mp, id, shardCount, clearingSchema),
    };
  const reporter = await fixtureKey("timed-mark-reporter"),
    feed = await pda(
      oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
      "mark",
      e(reporter.address),
      bytes,
    );
  const fixtureName =
    id === 3 ? "v03-t06" : id >= 5 ? "v03-takeover-" + id : "v03-payout-limits";
  const balances = bookSize?.balances ?? [
    id === 6 ? 1_002_000_000n : 1_004_100_000n,
    1_003_980_000n,
    1_054_080_000n,
  ];
  const actors = await Promise.all(
    ["A", "B", "C"].map(async (name, i) => {
      const signer = await fixtureKey(fixtureName + "-" + name),
        wallet = await fixtureKey(fixtureName + "-wallet-" + name),
        margin = await root(signer.address, 33),
        position = await k("iso", e(margin), bytes, zero),
        shard = await isolatedPositionShard(position, id, shardCount, clearingSchema);
      return {
        name,
        signer,
        wallet,
        margin,
        position,
        record: await rec(position),
        shard,
        amount: balances[i],
      };
    }),
  );
  const [A, B, C] = actors;
  const cl = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  const position = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(key));
  const send = async (
    name: string,
    ix: Instruction[],
    signers: (typeof actors)[number]["signer"][] = [],
    error?: number,
  ) => {
    const writable = error === undefined ? [] : [...new Set(ix.flatMap(i => (i.accounts ?? [])
      .filter(a => a.role === AccountRole.WRITABLE || a.role === AccountRole.WRITABLE_SIGNER).map(a => a.address)))];
    const before = await Promise.all(writable.map(key => h.read(key)));
    const result = await h.send(
      "portfolio " +
        (id === 3 ? "T06 " : id >= 5 ? "individual " : "payout limits ") +
        name,
      ix,
      signers,
      error,
    );
    if (writable.length) assert.deepEqual(await Promise.all(writable.map(key => h.read(key))), before, name);
    return result;
  };
  let unrelated: { margin: Address; amount: bigint } | undefined;
  if (allocatedTarget !== undefined) {
    const initial = await cl();
    const amount =
      allocatedTarget -
      initial.activeAtoms -
      initial.feeAtoms -
      initial.settlementAtoms -
      sum(balances) -
      bookCollateral;
    assert(amount > 0n);
    const margin = await root(c.owner.address, 44);
    await send(
      "fund unrelated ten-million-dollar allocation",
      [
        v.getCreateMarginInstruction({
          owner: c.owner,
          domain,
          margin,
          id: 44,
          mode: 0,
        }),
        getMintToInstruction({
          mint,
          token: c.wallet,
          mintAuthority: payer,
          amount,
        }),
        moveDeposit(c.owner, c.wallet, margin, amount),
      ],
      [c.owner],
    );
    unrelated = { margin, amount };
  }
  const baseline = await cl(),
    baseVault = await token(vault);
  await send(
    "rent and independently funded maker capital",
    [
      getTransferSolInstruction({
        source: payer,
        destination: governance.address,
        amount: 150_000_000n,
      }),
      getTransferSolInstruction({
        source: payer,
        destination: maker.signer.address,
        amount: 100_000_000n,
      }),
      getMintToInstruction({
        mint,
        token: maker.source.address,
        mintAuthority: payer,
        amount: bookCollateral + 1n,
      }),
      moveDeposit(
        maker.signer,
        maker.source.address,
        maker.margin,
        bookCollateral,
      ),
    ],
    [maker.signer],
  );
  await send(
    "initialize separate market insurance",
    [
      v.getInitializeMarketReservesInstruction({
        governance,
        protocol,
        domain,
        market,
        mint,
        insuranceAuthority,
        insuranceVault,
        insurance,
        fees,
        settlement,
      }),
      v.getTopUpInsuranceInstruction({
        funder: maker.signer,
        source: maker.source.address,
        domain,
        market,
        mint,
        insuranceAuthority,
        insuranceVault,
        insurance,
        amount: 1n,
      }),
    ],
    [governance, maker.signer],
  );
  await send(
    "allocate market exposure and risk layout",
    [
      v.getInitializeExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget,
        maximum: bookLots,
        makerStressBps: 200,
      }),
      v.getConfigureRiskLayoutInstruction({
        governance,
        protocol,
        market,
        layout,
        shards: shardCount,
        tickWidth: bookSize?.tickWidth ?? width,
        cohortBaseCap: 4n * bookLots,
      }),
    ],
    [governance],
  );
  const levels = c.levels.map((r, i) => ({
    ...r,
    endLots: i === 0 ? (bookSize?.depth ?? 4n * lots) : 0n,
  }));
  await send(
    "publish neutral two-sided book",
    [
      m.getCreateBookInstruction(
        {
          owner: maker.signer,
          book,
          price: maker.price,
          capital: mp,
          domain,
          market,
          id: maker.id,
          shape: {
            ...c.shape,
            bids: levels,
            asks: levels,
            longCap: bookLots,
            shortCap: bookLots,
          },
          updater: maker.signer.address,
          expiry: 1_000_000n,
        },
        { programAddress: maker.producer },
      ),
      c.publish(maker, 0n, 100_000n),
    ],
    [maker.signer],
  );
  await send(
    "commit neutral maker collateral",
    [
      v.getOpenMakerLaneInstruction({
        governance,
        owner: maker.signer,
        protocol,
        registration: maker.registration,
        margin: maker.margin,
        market,
        budget,
        position: mp,
        lane: maker.lane,
        producer: maker.producer,
        programData: maker.programData,
        book,
        price: maker.price,
        amount: bookCollateral,
        baseLimit: bookLots,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: maker.margin,
        position: mp,
        record: maker.record,
      }),
    ],
    [governance, maker.signer],
  );
  const funding = bookSize?.funding ? await k("fund", bytes) : undefined;
  let mark = 100_000n;
  const refresh = async (price: bigint, fractionalMillionths = 0n) => {
    const src = oracle.getLocalMarkDecoder().decode(await read(feed));
    await send(
      "publish mark " + price,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: src.sequence,
          price: price * 1_000_000n + fractionalMillionths,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await send("authenticate mark " + price, [
      refreshPortfolioMark({
        domain,
        funding,
        market,
        marketState,
        risk,
        feed,
      }),
    ]);
    mark = price;
  };
  await refresh(mark);
  await send(
    "activate dedicated market",
    [
      await c.activateFundedMarket({
        governance,
        protocol,
        domain,
        market,
        marketState,
        risk,
        insurance,
        fees,
        budget,
        layout,
        revision: v.getMarketStateDecoder().decode(await read(marketState))
          .revision,
      }),
    ],
    [governance],
  );
  const provision = async (a: typeof A) => {
    await send(
      "provision " + a.name,
      [
        getTransferSolInstruction({
          source: payer,
          destination: a.signer.address,
          amount: 50_000_000n,
        }),
        getCreateAccountInstruction({
          payer,
          newAccount: a.wallet,
          lamports: await h.rent(165),
          space: 165n,
          programAddress: TOKEN_PROGRAM_ADDRESS,
        }),
        getInitializeAccount3Instruction({
          account: a.wallet.address,
          mint,
          owner: a.signer.address,
        }),
        getMintToInstruction({
          mint,
          token: a.wallet.address,
          mintAuthority: payer,
          amount: a.amount,
        }),
      ],
      [a.wallet],
    );
    await send(
      "fund isolated trader " + a.name,
      [
        v.getCreateMarginInstruction({
          owner: a.signer,
          domain,
          margin: a.margin,
          id: 33,
          mode: 0,
        }),
        v.getCreateIsolatedPositionInstruction({
          owner: a.signer,
          margin: a.margin,
          market,
          position: a.position,
          subId: 0,
        }),
        moveDeposit(a.signer, a.wallet.address, a.margin, a.amount),
        v.getMoveIsolatedCashInstruction({
          owner: a.signer,
          margin: a.margin,
          position: a.position,
          amount: a.amount,
          toPosition: true,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin: a.margin,
          position: a.position,
          record: a.record,
        }),
      ],
      [a.signer],
    );
  };
  for (const a of actors) await provision(a);
  type Actor = typeof A;
  const rowPage = (a: { shard: number }, side: "long" | "short"): RiskPage => ({
    market: id,
    side,
    shard: a.shard,
    index: 0n,
  });
  const pages = [
    rowPage(A, "long"),
    rowPage(B, "short"),
    rowPage(C, "long"),
    rowPage(maker, "short"),
  ];
  const keys = await Promise.all(pages.map(riskPageAddress));
  for (const [i, page] of pages.entries())
    if (!(await h.read(keys[i]))) await prepare(page);
  const traces: {
    label: string;
    pool: bigint;
    fees: bigint;
    wallet: bigint;
    cash: bigint[];
    claims: bigint[];
  }[] = [];
  // The new market is isolated from previous fixture balances. Every other domain allocation is the fixed opening balance.
  const inspect = async (
    label: string,
    expectedPool: bigint,
    fee: bigint,
    cash: bigint[],
    q: bigint[],
    trading: bigint[],
  ) => {
    const members = [...actors, maker];
    const positions = await Promise.all(
      members.map((a) => position(a.position)),
    );
    const claims = positions.map(
      (p) =>
        p.core.q * mark * scale -
        p.core.basis +
        p.core.trading +
        p.core.funding +
        p.core.checkpoint,
    );
    const total = await cl(),
      rawPool = v.getSettlementShardDecoder().decode(await read(settlement)),
      fs = v.getFeeLaneDecoder().decode(await read(fees));
    const effective=clearingSchema===7 ? effectiveMarketFees(fs,await Promise.all((await marketFeeCounters(market)).map(async key=>getFeeCounterDecoder().decode(await read(key))))) : {...fs,pending:0n};
    const current = v.getMarketRiskEntryDecoder().decode(await read(risk));
    assert.deepEqual(
      [current.price, current.fundingIndex, current.settlementStatus],
      [mark * 1_000_000n, 0n, 0],
      label,
    );
    assert.deepEqual(
      positions.map((p) => p.cash),
      [...cash, bookCollateral],
      label,
    );
    assert.deepEqual(
      positions.map((p) => p.core.q),
      [...q, 0n],
      label,
    );
    assert.deepEqual(
      positions.map((p) => p.core.trading),
      [...trading, 0n].map((n) => n * scale),
      label,
    );
    for (const p of positions)
      assert.deepEqual([p.core.funding, p.core.checkpoint], [0n, 0n], label);
    assert.equal(positions[3].core.basis, 0n, label);
    assert.equal(sum(positions.map((p) => p.core.q)), 0n, label);
    assert.deepEqual(
      [sum(claims), rawPool.poolSubatoms, rawPool.dustSubatoms],
      [expectedPool * scale, expectedPool * scale, 0n],
      label,
    );
    assert.deepEqual(
      [
        effective.protocolAtoms + effective.insuranceAtoms,
        effective.insuranceAtoms,
        BigInt(fs.insuranceCarry),
      ],
      [fee, fee / 4n, fee % 4n],
      label,
    );
    if (unrelated) {
      assert.equal(
        getV03MarginDecoder(clearingSchema).decode(await read(unrelated.margin)).cash,
        unrelated.amount,
        label,
      );
      assert.equal(
        (await token(vault)) -
          total.activeAtoms -
          total.feeAtoms -
          total.settlementAtoms,
        7n,
        label,
      );
    }
    const wallets = sum(
      await Promise.all(actors.map((a) => token(a.wallet.address))),
    );
    assert.deepEqual(
      [
        total.activeAtoms - baseline.activeAtoms - effective.pending,
        total.settlementAtoms - baseline.settlementAtoms,
        total.feeAtoms - baseline.feeAtoms + effective.pending,
      ],
      [sum(cash) + bookCollateral, expectedPool, fee],
      label,
    );
    assert.equal(
      (await token(vault)) - baseVault,
      sum(cash) + bookCollateral + expectedPool + fee,
      label,
    );
    assert.equal(
      wallets + sum(cash) + expectedPool + fee,
      sum(balances),
      label,
    );
    assert.equal(await token(insuranceVault), 1n, label);
    const cells = new Map<
      Address,
      { count: number; q: bigint; w: bigint; cash: bigint; gen: bigint }
    >();
    for (const [i, p] of positions.entries()) {
      const rec = v
          .getExecutionRecordDecoder()
          .decode(await read(members[i].record)),
        leg = p.core;
      assert.equal(rec.indexed, Number(leg.q !== 0n), label);
      if (!leg.q) continue;
      const w =
        leg.basis - p.cash * scale - leg.trading - leg.funding - leg.checkpoint;
      const signed = leg.q < 0n ? -w : w,
        den =
          (leg.q < 0n ? -leg.q : leg.q) * width * quoteUnits.perPriceSubatom;
      assert(signed >= 0n && signed < den, label);
      assert.deepEqual(
        [rec.pageId, rec.offset, rec.side, rec.shard],
        [0n, 0, Number(leg.q < 0n), members[i].shard],
        label,
      );
      const key = keys[i],
        cell = cells.get(key) ?? {
          count: 0,
          q: 0n,
          w: 0n,
          cash: 0n,
          gen: rec.cohortGeneration,
        };
      assert.equal(cell.gen, rec.cohortGeneration, label);
      cell.count++;
      cell.q += leg.q;
      cell.w += w;
      cell.cash += p.cash * (clearingSchema >= 3 ? scale : 1n);
      cells.set(key, cell);
    }
    for (const key of new Set(keys)) {
      const raw = Buffer.from(await read(key)),
        cell = cells.get(key),
        offset = 41;
      assert.equal(raw.readBigUInt64LE(33), cell ? 1n : 0n, label);
      assert.equal(raw.readUInt32LE(offset), cell?.count ?? 0, label);
      assert.deepEqual(
        [
          signed128(raw, offset + 12),
          signed128(raw, offset + 28),
          signed128(raw, offset + 44),
        ],
        [cell?.q ?? 0n, cell?.w ?? 0n, cell?.cash ?? 0n],
        label,
      );
      if (cell) assert.equal(raw.readBigUInt64LE(offset + 4), cell.gen, label);
    }
    traces.push({
      label,
      pool: expectedPool,
      fees: fee,
      wallet: wallets,
      cash,
      claims,
    });
  };
  const feeAt = (price: bigint, quantity: bigint) =>
    (quantity * price * 2n + 9999n) / 10_000n;
  const makeOrder = (
    a: Actor,
    buy: boolean,
    price: bigint,
    net: bigint,
    quantity: bigint,
    makerSide: "long" | "short" = "short",
  ) =>
    order(
      buy,
      quantity,
      net,
      [quantity],
      false,
      [pages[actors.indexOf(a)], rowPage(maker, makerSide)],
      {
        nominees: [maker],
        traderSigner: a.signer,
        marketId: id,
        isolatedMargin: a.margin,
        isolatedPosition: a.position,
        fee: feeAt(price, quantity),
      },
    );
  const relay = async (
    buyer: Actor,
    seller: Actor,
    price: bigint,
    reject = false,
    quantity = bookLots,
  ) => {
    const charge = feeAt(price, quantity),
      gross = quantity * price;
    const buy = await makeOrder(buyer, true, price, gross + charge, quantity),
      sell = await makeOrder(
        seller,
        false,
        price,
        gross - charge + (reject ? 1n : 0n),
        quantity,
      );
    const instructions = [buy, sell];
    await send(
      (reject ? "rollback " : "relay ") + buyer.name + "/" + seller.name,
      instructions,
      [buyer.signer, seller.signer],
      reject ? 6026 : undefined,
    );
  };
  const reprice = async (price: bigint) => {
    await refresh(price);
    const seq = m.getPriceDecoder().decode(await read(maker.price)).sequence;
    await send(
      "publish confirmed quote " + price,
      [c.publish(maker, seq, price)],
      [maker.signer],
    );
  };
  const input = (a: Actor) => ({
    domain,
    market,
    marketState,
    risk,
    layout,
    ledger,
    margin: a.margin,
    record: a.record,
  });
  const collect = async (a: Actor) => {
    const ix = v.getCollectLossInstruction({ ...input(a), signer: payer });
    await send("collect loss " + a.name, [
      {
        ...ix,
        accounts: [
          ...ix.accounts,
          ...[a.position, settlement, keys[actors.indexOf(a)]].map(
            (address) => ({ address, role: AccountRole.WRITABLE }),
          ),
        ],
      },
    ]);
  };
  const pay = (a: Actor, amount: bigint, open = false, minimum = amount) =>
    buildV03ProfitPayment(
      { ...input(a), signer: a.signer, requested: amount, minimum },
      {
        settlement,
        position: a.position,
        pages: open ? [keys[actors.indexOf(a)]] : [],
      },
    );
  const save = async () => {
    await main.flush();
    writeFileSync(
      dir + "/summary.json",
      serialized({
        stats: main.checks,
        market: id,
        traders: actors.map((a) => a.position),
        maker: mp,
        traces,
      }),
    );
  };
  return {
    A,
    B,
    C,
    actors,
    balances,
    relay,
    provision,
    refresh,
    makeOrder,
    maker,
    reporter,
    feed,
    reprice,
    inspect,
    pay,
    collect,
    input,
    send,
    keys,
    settlement,
    id,
    marketState,
    risk,
    save,
    cl,
  };
}

export async function verifyCounterpartyLifecycle(c: SettlementHarness) {
  const {
    A,
    B,
    C,
    balances,
    relay,
    reprice,
    inspect,
    pay,
    collect,
    input,
    send,
    settlement,
    id,
    marketState,
    risk,
    save,
  } = await createCounterpartyFixture(c, 3);
  const { mint, vaultAuthority, vault, token } = c;
  const flat = [0n, 0n, 0n],
    opened = [lots, -lots, 0n],
    replaced = [0n, -lots, lots];
  const openCash = [1_002_100_000n, 1_001_980_000n, balances[2]],
    closedA = [1000n * usd, openCash[1], 1_051_980_000n];
  await inspect("funded fixture", 0n, 0n, balances, flat, flat);
  await relay(A, B, 100_000n, true);
  await inspect(
    "second order refusal rolls back first",
    0n,
    0n,
    balances,
    flat,
    flat,
  );
  await relay(A, B, 100_000n);
  await inspect("A buys and B sells", 0n, 4n * usd, openCash, opened, flat);
  await reprice(105_000n);
  await inspect("first mark increase", 0n, 4n * usd, openCash, opened, flat);
  await relay(C, A, 105_000n);
  await inspect("A closes against C", 0n, 8_200_000n, closedA, replaced, [
    500n * usd,
    0n,
    0n,
  ]);
  await collect(B);
  const paidB = [closedA[0], 501_980_000n, closedA[2]];
  await inspect(
    "B loss funds the market",
    500n * usd,
    8_200_000n,
    paidB,
    replaced,
    [500n * usd, 0n, 0n],
  );
  const bundle = buildV03SettleAndWithdraw(
    { ...input(A), requested: 500n * usd, minimum: 500n * usd },
    { settlement, position: A.position },
    {
      owner: A.signer,
      mint,
      vaultAuthority,
      vault,
      wallet: A.wallet.address,
      amount: 1500n * usd,
    },
    [{ id, state: marketState, risk }],
    { amount: 1500n * usd, pages: [] },
  );
  await send("A pays closed claim and withdraws 1500", bundle, [A.signer]);
  const exitA = [0n, paidB[1], paidB[2]];
  await inspect("A leaves with 1500", 0n, 8_200_000n, exitA, replaced, flat);
  assert.equal(await token(A.wallet.address), 1500n * usd);
  await reprice(99_000n);
  await inspect("rebound for short B", 0n, 8_200_000n, exitA, replaced, flat);
  await collect(C);
  const paidC = [0n, paidB[1], 451_980_000n];
  await inspect(
    "C loss funds the market",
    600n * usd,
    8_200_000n,
    paidC,
    replaced,
    flat,
  );
  await send(
    "B open profit ineligible",
    [pay(B, 600n * usd, true)],
    [B.signer],
    6012,
  );
  await inspect(
    "open B cannot claim 600",
    600n * usd,
    8_200_000n,
    paidC,
    replaced,
    flat,
  );
  await relay(B, C, 99_000n);
  await inspect(
    "B and C close",
    600n * usd,
    12_160_000n,
    [0n, 500n * usd, 450n * usd],
    flat,
    [0n, 600n * usd, 0n],
  );
  await send("B funds closed 600", [pay(B, 600n * usd)], [B.signer]);
  await inspect(
    "B receives six hundred",
    0n,
    12_160_000n,
    [0n, 1100n * usd, 450n * usd],
    flat,
    flat,
  );
  await save();
}
