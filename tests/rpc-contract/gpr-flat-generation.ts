import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import {
  AccountRole,
  getAddressDecoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import {
  getTransferSolInstruction,
  SYSTEM_PROGRAM_ADDRESS,
} from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  getV03IsolatedDecoder,
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
  isolatedPositionShard,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { buildV03ProfitPayment } from "@rivalt/sdk/v03-execution";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { Keypair } from "@solana/web3.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";

const r = (address: Address) => ({ address, role: AccountRole.READONLY });
const w = (address: Address) => ({ address, role: AccountRole.WRITABLE });
const sig = (address: Address, writable = false) => ({
  address,
  role: writable ? AccountRole.WRITABLE_SIGNER : AccountRole.READONLY_SIGNER,
});
const ix = (
  name: string,
  accounts: ReturnType<typeof r>[],
  data = Buffer.alloc(0),
): Instruction => ({
  programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  accounts,
  data: Buffer.concat([
    createHash("sha256")
      .update("global:" + name)
      .digest()
      .subarray(0, 8),
    data,
  ]),
});
const append = (i: Instruction, ...accounts: ReturnType<typeof w>[]) => ({
  ...i,
  accounts: [...(i.accounts ?? []), ...accounts],
});

export async function verifyFlatGeneration(c: SettlementHarness) {
  const {
    h,
    read,
    k,
    e,
    num,
    zero,
    domain,
    payer,
    governance,
    protocol,
    ledger,
    mint,
    owner,
    wallet,
    vault,
    vaultAuthority,
  } = c;
  const id = v.getDomainDecoder().decode(await read(domain)).nextMarket;
  const mid = num(id),
    market = await k("market", mid),
    marketState = await k("mstate", mid);
  const risk = await k("risk_snap", zero, mid),
    layout = await k("risk_layout", mid),
    budget = await k("exposure_cap", mid, zero);
  const registry = await k("gpr_registry", e(market)),
    word = Buffer.alloc(8);
  word.writeBigUInt64LE(1n);
  const generation = await k("gpr_gen", e(market), word),
    evidence = await k("default_case", e(domain), mid, word);
  const fees = await k("fee", mid, zero),
    settlement = await k("settle", mid, zero),
    insurance = await k("ins", mid);
  const insuranceAuthority = await k("ins_auth", mid),
    insuranceVault = await k("ins_vault", mid, e(mint));
  const journal = await k("ins_journal", e(domain), mid, zero),
    role = await k("role", zero, mid, Uint8Array.of(2), e(owner.address));
  const feed = await c.pda(
    oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    "mark",
    e(owner.address),
    mid,
  );
  const common = {
    governance,
    protocol,
    domain,
    market,
    marketState,
    risk,
    layout,
    budget,
    fees,
    insurance,
    settlement,
    ledger,
  };
  let audit: (() => Promise<void>) | undefined;
  let audited = 0;
  const send = async (
    label: string,
    xs: Instruction[],
    signers: Keypair[] = [],
    err?: ExpectedInstructionError,
  ) => {
    await h.send("portfolio GPR " + label, xs, signers, err);
    if (audit) {
      await audit();
      audited++;
    }
  };
  const mark = async (price: bigint) => {
    const prior = oracle.getLocalMarkDecoder().decode(await read(feed));
    await send(
      "publish mark " + price,
      [
        oracle.getPublishInstruction({
          authority: owner,
          feed,
          expected: prior.sequence,
          price: price * 1_000_000n,
          confidence: 0n,
        }),
      ],
      [owner],
    );
    await send("authenticate mark " + price, [
      v.getRefreshRiskSnapshotInstruction({ ...common, feed }),
    ]);
  };
  const position = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(key));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement)).poolSubatoms;
  const money = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  const status = async () =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk))
      .settlementStatus;
  const caseState = async () => {
    const b = Buffer.from(await read(generation));
    assert.equal(getAddressDecoder().decode(b.subarray(8, 40)), market);
    return [40, 48, 56, 64, 72].map((i) => b.readBigUInt64LE(i));
  };
  const initialLedger = await money();
  const unsolicited =
    (await c.token(vault)) -
    initialLedger.activeAtoms -
    initialLedger.settlementAtoms -
    initialLedger.feeAtoms;
  assert(unsolicited >= 0n);
  const before = async (keys: Address[]) =>
    Promise.all(keys.map((key) => h.read(key)));
  // Enumerate the known fixture population independently of the clearing registry.
  const rootKeys = [
    c.makers[0].margin,
    c.makers[1].margin,
    await c.root(owner.address, 3401),
    await c.root(c.makers[2].signer.address, 3402),
    await c.root(owner.address, 3403),
  ];
  const posKeys = await Promise.all(
    rootKeys.map((margin) => k("iso", e(margin), mid, zero)),
  );
  const sum = (values: bigint[]) => values.reduce((a, b) => a + b, 0n);
  const roots = async () =>
    sum(
      await Promise.all(
        rootKeys.map(async (key) => {
          const bytes = await h.read(key);
          return bytes
            ? getV03MarginDecoder(clearingSchema).decode(bytes).cash
            : 0n;
        }),
      ),
    );
  const initialRoots = await roots();
  audit = async () => {
    const [
      bank,
      physical,
      rootCash,
      posData,
      genData,
      poolData,
      feeData,
      riskData,
    ] = await Promise.all([
      money(),
      c.token(vault),
      roots(),
      Promise.all(posKeys.map((key) => h.read(key))),
      h.read(generation),
      h.read(settlement),
      h.read(fees),
      h.read(risk),
    ]);
    const rows = posData.flatMap((raw) =>
      raw ? [getV03IsolatedDecoder(clearingSchema).decode(raw)] : [],
    );
    const resources = poolData
      ? v.getSettlementShardDecoder().decode(poolData)
      : undefined;
    const fee = feeData ? v.getFeeLaneDecoder().decode(feeData) : undefined;
    const marketRisk = riskData
      ? getV03MarketRiskEntryDecoder(clearingSchema).decode(riskData)
      : undefined;
    const gen = genData ? Buffer.from(genData) : undefined;
    const scale = quoteUnits.perAtom,
      price = (marketRisk?.price ?? 0n) * quoteUnits.perPriceSubatom;
    const index = marketRisk?.fundingIndex ?? 0n;
    let historicalClaims = 0n,
      impairment = 0n;
    if (gen) {
      const count = gen.readUInt32LE(80);
      for (let n = 0; n < count; n++) {
        const at = 84 + n * 81,
          face = gen.readBigUInt64LE(at + 64),
          right = gen.readBigUInt64LE(at + 72);
        impairment += face - right;
        if (gen[at + 80] === 0) historicalClaims += right;
      }
    }
    const reserved = gen?.readBigUInt64LE(64) ?? 0n;
    const writeoff = gen?.readBigUInt64LE(72) ?? 0n;
    if (gen) assert.equal(writeoff, 20n); // 100 closed loss less the 80 actually collected.
    const poolUnits = resources?.poolSubatoms ?? 0n;
    assert.equal(sum(rows.map((p) => p.core.q)), 0n);
    assert.equal(
      bank.activeAtoms - initialLedger.activeAtoms,
      rootCash - initialRoots + sum(rows.map((p) => p.cash)),
    );
    assert.equal(
      bank.feeAtoms - initialLedger.feeAtoms,
      (fee?.protocolAtoms ?? 0n) + (fee?.insuranceAtoms ?? 0n),
    );
    assert.equal(
      (bank.settlementAtoms - initialLedger.settlementAtoms) * scale,
      poolUnits + (resources?.dustSubatoms ?? 0n) + reserved * scale,
    );
    assert.equal(
      physical,
      unsolicited + bank.activeAtoms + bank.feeAtoms + bank.settlementAtoms,
    );
    assert.equal(historicalClaims, reserved);
    const liveClaims = sum(
      rows.map(
        ({ core: p }) =>
          p.q * price -
          p.basis +
          p.trading +
          p.funding +
          p.checkpoint -
          p.q * index,
      ),
    );
    const journal = (impairment - writeoff) * scale;
    assert.equal(
      liveClaims +
        historicalClaims * scale -
        poolUnits -
        reserved * scale +
        journal,
      0n,
    );
  };
  await send("fund local market setup", [
    getTransferSolInstruction({
      source: payer,
      destination: governance.address,
      amount: 150_000_000n,
    }),
    getTransferSolInstruction({
      source: payer,
      destination: owner.address,
      amount: 100_000_000n,
    }),
    getMintToInstruction({
      mint,
      token: wallet,
      mintAuthority: payer,
      amount: 400n,
    }),
  ]);
  await send(
    "list fresh isolated market",
    [
      v.getListMarketInstruction({ ...common, id, crossEligible: 2 }),
      ix("initialize_gpr_registry", [
        sig(payer.address, true),
        r(market),
        w(registry),
        r(SYSTEM_PROGRAM_ADDRESS),
      ]),
      oracle.getInitializeInstruction({ authority: owner, feed, market: id }),
    ],
    [governance, owner],
  );
  await send(
    "configure current risk",
    [
      v.getConfigureMarketInstruction({
        ...common,
        revision: 1n,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
      v.getInitializeLocalRiskInstruction({ ...common, confidenceBps: 100 }),
    ],
    [governance],
  );
  await mark(100n);
  await send(
    "set isolated capital limit and tick layout",
    [
      v.getInitializeExposureBudgetInstruction({
        ...common,
        maximum: 8n,
        makerStressBps: 200,
      }),
      v.getConfigureRiskLayoutInstruction({
        ...common,
        shards: 16,
        tickWidth: 1_000_000_000_000n,
        cohortBaseCap: 20n,
      }),
    ],
    [governance],
  );
  await send(
    "create insurance and zero draw allowance",
    [
      v.getInitializeMarketReservesInstruction({
        ...common,
        mint,
        insuranceAuthority,
        insuranceVault,
      }),
      v.getInitializeInsuranceJournalInstruction({
        ...common,
        journal,
        limit: 0n,
      }),
      v.getTopUpInsuranceInstruction({
        ...common,
        funder: owner,
        mint,
        insuranceAuthority,
        insuranceVault,
        source: wallet,
        amount: 1n,
      }),
    ],
    [governance, owner],
  );
  await send(
    "appoint market guardian",
    [
      v.getGrantRoleInstruction({
        ...common,
        role,
        tag: 2,
        key: owner.address,
        expiry: 4_000_000_000n,
      }),
    ],
    [governance],
  );

  const newMaker = async (base: (typeof c.makers)[number], capital: bigint) => {
    const position = await k("iso", e(base.margin), mid, zero),
      record = await c.rec(position);
    const book = await c.pda(
      base.producer,
      "book",
      e(base.signer.address),
      e(position),
    );
    const maker = {
      ...base,
      position,
      record,
      book,
      price: await c.pda(base.producer, "price", e(book)),
      lane: await k("maker_cap", num(base.id), mid, zero),
      shard: await isolatedPositionShard(position, id, 16, clearingSchema),
    };
    const levels = c.levels.map((level) => ({
      ...level,
      endLots: level.endLots ? 4n : 0n,
    }));
    await send(
      "provide maker collateral " + base.id,
      [
        getTransferSolInstruction({
          source: payer,
          destination: base.signer.address,
          amount: 100_000_000n,
        }),
        getMintToInstruction({
          mint,
          token: base.source.address,
          mintAuthority: payer,
          amount: capital,
        }),
        c.moveDeposit(base.signer, base.source.address, base.margin, capital),
      ],
      [base.signer],
    );
    await send(
      "create two-sided book " + base.id,
      [
        m.getCreateBookInstruction(
          {
            owner: base.signer,
            book,
            price: maker.price,
            capital: position,
            domain,
            market,
            id: base.id,
            shape: {
              ...c.shape,
              longCap: 4n,
              shortCap: 4n,
              bids: levels,
              asks: levels,
            },
            updater: base.signer.address,
            expiry: 1_000_000n,
          },
          { programAddress: base.producer },
        ),
        c.publish(maker, 0n, 100n),
      ],
      [base.signer],
    );
    const bind = v.getOpenMakerLaneInstruction({
      ...common,
      owner: base.signer,
      registration: base.registration,
      margin: base.margin,
      position,
      lane: maker.lane,
      producer: base.producer,
      programData: base.programData,
      book,
      price: maker.price,
      amount: capital,
      baseLimit: 4n,
    });
    if (base === c.makers[0]) {
      const watched = [registry, budget, base.margin, position, maker.lane],
        saved = await before(watched);
      await send(
        "refuse omitted registration",
        [bind],
        [governance, base.signer],
        6027,
      );
      assert.deepEqual(await before(watched), saved);
    }
    await send(
      "register funded maker " + base.id,
      [
        append(bind, w(registry)),
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin: base.margin,
          position,
          record,
        }),
      ],
      [governance, base.signer],
    );
    return maker;
  };
  const debtor = await newMaker(c.makers[0], 80n),
    freshMaker = await newMaker(c.makers[1], 150n);
  const revision = v
    .getMarketStateDecoder()
    .decode(await read(marketState)).revision;
  await send(
    "activate registered market",
    [v.getActivateLocalMarketInstruction({ ...common, revision })],
    [governance],
  );

  const newTrader = async (
    signer: Keypair,
    source: Address,
    rootId: number,
  ) => {
    const margin = await c.root(signer.address, rootId),
      position = await k("iso", e(margin), mid, zero),
      record = await c.rec(position);
    await send(
      "open funded trader " + rootId,
      [
        v.getCreateMarginInstruction({
          owner: signer,
          domain,
          margin,
          id: rootId,
          mode: 0,
        }),
        append(
          v.getCreateIsolatedPositionInstruction({
            owner: signer,
            margin,
            market,
            position,
            subId: 0,
          }),
          w(registry),
        ),
        c.moveDeposit(signer, source, margin, 150n),
        v.getMoveIsolatedCashInstruction({
          owner: signer,
          margin,
          position,
          amount: 150n,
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
      [signer],
    );
    return {
      signer,
      margin,
      position,
      record,
      shard: await isolatedPositionShard(position, id, 16, clearingSchema),
    };
  };
  const independent = c.makers[2];
  await send("fund second independent claimant", [
    getMintToInstruction({
      mint,
      token: independent.source.address,
      mintAuthority: payer,
      amount: 150n,
    }),
  ]);
  const alice = await newTrader(owner, wallet, 3401),
    bob = await newTrader(independent.signer, independent.source.address, 3402);
  const newAccount = await newTrader(owner, wallet, 3403);
  const prepared = new Set<Address>();
  const order = async (
    trader: typeof alice,
    maker: typeof debtor,
    buy: boolean,
    price: bigint,
  ) => {
    const pages: RiskPage[] = [];
    for (const shard of new Set([trader.shard, maker.shard]))
      for (const side of ["long", "short"] as const)
        for (const index of [-1n, 0n]) {
          const page = { market: id, shard, side, index },
            key = await riskPageAddress(page);
          // Adjacent page IDs have distinct PDA addresses; the directory is prepared once.
          if (!prepared.has(key)) {
            await c.prepare(page);
            prepared.add(key);
          }
          pages.push(page);
        }
    const order = await c.order(
      buy,
      1n,
      price + (buy ? 1n : -1n),
      undefined,
      false,
      pages,
      {
        marketId: id,
        traderSigner: trader.signer,
        isolatedMargin: trader.margin,
        isolatedPosition: trader.position,
        nominees: [maker],
      },
    );
    const withRegistry = append(order, r(registry));
    await c.prepareTable(withRegistry);
    return withRegistry;
  };
  for (const trader of [alice, bob])
    await send(
      "open long at 100 " + trader.position,
      [await order(trader, debtor, true, 100n)],
      [trader.signer],
    );
  await mark(150n);
  await send(
    "reprice executable books",
    [c.publish(debtor, 1n, 150n), c.publish(freshMaker, 1n, 150n)],
    [debtor.signer, freshMaker.signer],
  );
  for (const trader of [alice, bob])
    await send(
      "close long at 150 " + trader.position,
      [await order(trader, debtor, false, 150n)],
      [trader.signer],
    );
  const units = quoteUnits.perAtom;
  const positions = [
    debtor.position,
    freshMaker.position,
    alice.position,
    bob.position,
  ];
  const checkBook = async (q: bigint[], claims: bigint[], cash: bigint[]) => {
    const rows = await Promise.all(positions.map(position));
    assert.deepEqual(
      rows.map((x) => x.core.q),
      q,
    );
    assert.deepEqual(
      rows.map((x) => x.core.trading),
      claims.map((x) => x * units),
    );
    assert.deepEqual(
      rows.map((x) => x.cash),
      cash,
    );
  };
  await checkBook(
    [0n, 0n, 0n, 0n],
    [-100n, 0n, 50n, 50n],
    [80n, 150n, 148n, 148n],
  );
  const source = {
    ...common,
    margin: debtor.margin,
    position: debtor.position,
    record: debtor.record,
    evidence,
  };
  await send("verify deficit and collect 80", [
    v.getRecordDefaultPendingInstruction({ ...source, payer, epoch: 1n }),
    append(
      v.getCollectLossInstruction({ ...source, signer: payer }),
      w(debtor.position),
      w(settlement),
    ),
  ]);
  assert.equal(await status(), 1);
  assert.equal(await pool(), 80n * units);
  await send(
    "guardian opens explicit recovery",
    [
      v.getEnterDefaultRecoveryInstruction({
        ...source,
        guardian: owner,
        role,
      }),
    ],
    [owner],
  );
  await checkBook(
    [0n, 0n, 0n, 0n],
    [-20n, 0n, 50n, 50n],
    [0n, 150n, 148n, 148n],
  );
  const stale = await order(newAccount, freshMaker, true, 150n);
  const seal = (rows: Address[]) =>
    ix(
      "seal_flat_generation",
      [
        sig(payer.address, true),
        r(domain),
        r(market),
        r(marketState),
        w(risk),
        r(evidence),
        r(journal),
        w(settlement),
        r(ledger),
        w(registry),
        w(generation),
        r(SYSTEM_PROGRAM_ADDRESS),
        ...rows.map(w),
      ],
      word,
    );
  const redeem = (who: typeof alice, source: Address) =>
    ix("redeem_flat_generation", [
      sig(who.signer.address),
      r(domain),
      r(market),
      w(registry),
      w(generation),
      w(ledger),
      w(who.margin),
      r(source),
    ]);
  const watched = [
    ...positions,
    newAccount.position,
    registry,
    risk,
    settlement,
    ledger,
    generation,
  ];
  const saved = await before(watched);
  await send(
    "reject omitted flat creditor",
    [seal([newAccount.position, ...positions.slice(0, -1)])],
    [],
    6027,
  );
  assert.deepEqual(await before(watched), saved);
  await send(
    "late rejection rolls back seal and events",
    [seal([newAccount.position, ...positions]), redeem(bob, alice.position)],
    [bob.signer],
    6001,
  );
  assert.deepEqual(await before(watched), saved);
  const priorLedger = await money();
  await send("seal and reopen", [seal([newAccount.position, ...positions])]);
  assert.equal(await status(), 0);
  assert.equal(await pool(), 0n);
  assert.deepEqual(await money(), priorLedger);
  assert.deepEqual(await caseState(), [1n, 100n, 80n, 80n, 20n]);
  await checkBook([0n, 0n, 0n, 0n], [0n, 0n, 0n, 0n], [0n, 150n, 148n, 148n]);
  const after = await before(watched);
  await send(
    "reject stale signed generation",
    [stale],
    [newAccount.signer],
    6025,
  );
  assert.deepEqual(await before(watched), after);
  await send(
    "old source requires award materialization before new risk",
    [await order(bob, freshMaker, true, 150n)],
    [bob.signer],
    6012,
  );
  await send(
    "fresh same-market fill with old reserve outstanding",
    [await order(newAccount, freshMaker, true, 150n)],
    [newAccount.signer],
  );
  assert.equal((await position(newAccount.position)).core.q, 1n);
  assert.equal((await position(freshMaker.position)).core.q, -1n);
  assert.deepEqual(await caseState(), [1n, 100n, 80n, 80n, 20n]);

  await send(
    "foreign claimant rejected",
    [redeem(bob, alice.position)],
    [bob.signer],
    6001,
  );
  const priorWallet = await c.token(wallet),
    priorVault = await c.token(vault);
  const pay = redeem(alice, alice.position);
  await send("redeem old award", [pay], [owner]);
  assert.deepEqual(await caseState(), [1n, 100n, 80n, 40n, 20n]);
  const funded = getV03MarginDecoder(clearingSchema).decode(
    await read(alice.margin),
  );
  assert.equal(funded.cash, 40n);
  const paid = await before([ledger, alice.margin, generation]);
  await send("reject repeated redemption", [pay], [owner], 6012);
  assert.deepEqual(await before([ledger, alice.margin, generation]), paid);
  await send(
    "withdraw historical funds",
    [
      v.getWithdrawInstruction({
        owner,
        domain,
        vault,
        vaultAuthority,
        ledger,
        wallet,
        mint,
        margin: alice.margin,
        amount: 40n,
      }),
    ],
    [owner],
  );
  assert.equal(await c.token(wallet), priorWallet + 40n);
  assert.equal(await c.token(vault), priorVault - 40n);
  await mark(160n);
  await send(
    "publish fresh close price",
    [c.publish(freshMaker, 2n, 160n)],
    [freshMaker.signer],
  );
  await send(
    "close fresh exposure",
    [await order(newAccount, freshMaker, false, 160n)],
    [newAccount.signer],
  );
  const newProfit = buildV03ProfitPayment(
    {
      ...common,
      margin: newAccount.margin,
      record: newAccount.record,
      signer: newAccount.signer,
      requested: 10n,
      minimum: 10n,
    },
    { settlement, position: newAccount.position },
  );
  await send(
    "new claim cannot spend old reserve",
    [newProfit],
    [newAccount.signer],
    6035,
  );
  assert.equal(await pool(), 0n);
  assert.deepEqual(await caseState(), [1n, 100n, 80n, 40n, 20n]);
  await send("collect fresh loss", [
    append(
      v.getCollectLossInstruction({
        ...common,
        signer: payer,
        margin: freshMaker.margin,
        record: freshMaker.record,
      }),
      w(freshMaker.position),
      w(settlement),
    ),
  ]);
  await send("pay fresh gain at face value", [newProfit], [newAccount.signer]);
  await send(
    "redeem final old award",
    [redeem(bob, bob.position)],
    [bob.signer],
  );
  assert.equal((await caseState())[3], 0n);
  const final = await money();
  assert.equal(
    final.activeAtoms + final.settlementAtoms + final.feeAtoms + unsolicited,
    await c.token(vault),
  );
  writeFileSync(
    c.dir + "/gpr-result.json",
    c.serialized({
      market,
      id,
      epoch: 1,
      source: alice.position,
      destination: alice.margin,
      owner: owner.address,
      gross: 100,
      reserve: 80,
      deficit: 20,
      redeemed: 80,
      remaining: 0,
      withdrawn: 40,
      newProfit: 10,
      units,
      debtor: debtor.position,
      audited,
    }),
  );
}
