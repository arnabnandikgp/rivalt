/** Signed P06 cases run after the ordinary three-market fixture and its finalized replay. */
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
import {
  buildV03ProfitPayment,
  buildV03SettleAndWithdraw,
  withWithdrawalAccounts,
} from "@rivalt/sdk/v03-execution";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { fixtureKey } from "./harness.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";

export async function verifySettlement(
  c: SettlementHarness,
  crossPayment = false,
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
    owner,
    payer,
    mint,
    wallet,
    vault,
    vaultAuthority,
    makers,
    order,
    prepare,
    dirs,
    prepareTable,
    moveDeposit,
    token,
    rec,
    main,
    dir,
    serialized,
  } = c;
  const scale = quoteUnits.perAtom,
    bytes = num(1),
    market = await k("market", bytes),
    marketState = await k("mstate", bytes),
    risk = await k("risk_snap", zero, bytes),
    layout = await k("risk_layout", bytes),
    settlement = await k("settle", bytes, zero);
  const reporter = await fixtureKey("timed-mark-reporter"),
    base = makers[1],
    makerPosition = await k("iso", e(base.margin), bytes, zero),
    book = await pda(
      base.producer,
      "book",
      e(base.signer.address),
      e(makerPosition),
    ),
    maker = {
      ...base,
      position: makerPosition,
      book,
      price: await pda(base.producer, "price", e(book)),
      lane: await k("maker_cap", num(base.id), bytes, zero),
      record: await rec(makerPosition),
      shard: await isolatedPositionShard(makerPosition, 1, 16, clearingSchema),
    };
  const claimantId = crossPayment ? 32 : 30;
  const claimant = await root(owner.address, claimantId),
    claimRecord = await rec(claimant),
    debtor = await root(owner.address, claimantId + 1),
    position = await k("iso", e(debtor), bytes, zero),
    record = await rec(position),
    epoch = Buffer.alloc(8);
  epoch.writeBigUInt64LE(1n);
  const evidence = await k("default_case", e(domain), bytes, epoch);
  const currentRisk = async () =>
    getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
  const margin = async (key: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(key));
  const sb = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const cash = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  const send = (
    label: string,
    ix: Instruction[],
    signers: Keypair[] = [],
    error?: number,
  ) => h.send("portfolio settlement " + label, ix, signers, error);
  const tracked = [
    claimant,
    claimRecord,
    debtor,
    position,
    record,
    evidence,
    ledger,
    settlement,
    risk,
    vault,
    wallet,
    makerPosition,
    maker.record,
  ];
  const snapshot = () => Promise.all(tracked.map((key) => h.read(key)));
  const refuse = async (
    label: string,
    ix: Instruction[],
    signers: Keypair[],
    error: number,
  ) => {
    const before = await snapshot();
    await send(label, ix, signers, error);
    assert.deepEqual(await snapshot(), before, label);
  };
  const mark = async (id: number, price: bigint) => {
    const feed = await pda(
      oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
      "mark",
      e(reporter.address),
      num(id),
    );
    const src = oracle.getLocalMarkDecoder().decode(await read(feed));
    await send(
      "mark " + id + " at " + price,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: src.sequence,
          price: price * 1_000_000n,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await send("authenticate " + id, [
      v.getRefreshRiskSnapshotInstruction({
        domain,
        market: await k("market", num(id)),
        marketState: await k("mstate", num(id)),
        risk: await k("risk_snap", zero, num(id)),
        feed,
      }),
    ]);
  };
  const reprice = async (
    maker: typeof base,
    anchor: bigint,
    expectedEpoch: bigint,
  ) => {
    const sequence = m
      .getPriceDecoder()
      .decode(await read(maker.price)).sequence;
    await send(
      "quote " + anchor,
      [
        m.getPublishInstruction(
          {
            actor: maker.signer,
            book: maker.book,
            price: maker.price,
            expectedEpoch,
            expectedSequence: sequence,
            anchor,
          },
          { programAddress: maker.producer },
        ),
      ],
      [maker.signer],
    );
  };
  const extra = (
    ix: Instruction,
    writable: Address[] = [],
    readonly: Address[] = [],
  ): Instruction => ({
    ...ix,
    accounts: [
      ...(ix.accounts ?? []),
      ...writable.map((address) => ({ address, role: AccountRole.WRITABLE })),
      ...readonly.map((address) => ({ address, role: AccountRole.READONLY })),
    ],
  });
  const short: RiskPage = {
    market: 1,
    side: "short",
    index: 0n,
    shard: await isolatedPositionShard(position, 1, 16, clearingSchema),
  };
  const makerPages: RiskPage[] = [
    { market: 1, side: "short", index: 0n, shard: maker.shard },
    { market: 1, side: "long", index: -1n, shard: maker.shard },
  ];
  const ensurePage = async (page: RiskPage) => {
    const address = await riskPageAddress(page);
    if (!(await h.read(address))) {
      for (const node of await riskDirectoryPath(page))
        if (await h.read(node.address)) dirs.add(node.address);
      await prepare(page);
    }
    return address;
  };
  const pageKey = await ensurePage(short);
  for (const p of makerPages) await ensurePage(p);
  tracked.push(
    pageKey,
    ...(await Promise.all(makerPages.map(riskPageAddress))),
  );
  await send("fund claimant and debtor wallets", [
    getMintToInstruction({
      mint,
      token: wallet,
      mintAuthority: payer,
      amount: 150n,
    }),
  ]);
  await send(
    "create claimant portfolio",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: claimant,
        id: claimantId,
        mode: 1,
      }),
      moveDeposit(owner, wallet, claimant, 100n),
      v.getPrepareCrossRecordInstruction({
        payer,
        margin: claimant,
        record: claimRecord,
      }),
    ],
    [owner],
  );
  await send(
    "create isolated ETH debtor",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: debtor,
        id: claimantId + 1,
        mode: 0,
      }),
      v.getCreateIsolatedPositionInstruction({
        owner,
        margin: debtor,
        position,
        market,
        subId: 0,
      }),
      moveDeposit(owner, wallet, debtor, 31n),
      v.getMoveIsolatedCashInstruction({
        owner,
        margin: debtor,
        position,
        amount: 31n,
        toPosition: true,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: debtor,
        position,
        record,
      }),
    ],
    [owner],
  );
  const trade = async (buy: boolean, price: bigint, isolated = false) => {
    const ix = await order(
      buy,
      1n,
      price + (buy ? 1n : -1n),
      [1n],
      !isolated,
      isolated ? [short, ...makerPages] : makerPages,
      {
        marketId: 1,
        crossMargin: claimant,
        isolatedMargin: debtor,
        isolatedPosition: position,
        nominees: [maker],
        structural: 1n,
      },
    );
    await prepareTable(ix);
    await send(
      "trade ETH " + (isolated ? "debtor " : "claimant ") + price,
      [ix],
      [owner],
    );
  };
  await mark(1, 100n);
  await reprice(maker, 100n, 1n);
  await trade(true, 100n);
  await mark(1, 150n);
  await reprice(maker, 150n, 1n);
  await trade(false, 150n);
  const account = await margin(claimant);
  assert.deepEqual(
    [account.slots[0].q, account.slots[0].trading, account.cash],
    [0n, 50n * scale, 98n],
  );
  const payInput = {
    domain,
    market,
    marketState,
    risk,
    layout,
    ledger,
    margin: claimant,
    record: claimRecord,
  };
  const payment = (signer: Keypair, requested: bigint, minimum: bigint) =>
    buildV03ProfitPayment(
      { ...payInput, signer, requested, minimum },
      { settlement },
    );
  if (crossPayment) {
    const btc = makers[2];
    const btcPool = await k("settle", num(0), zero);
    const btcInputs = [{ state: c.marketState, risk: c.risk }];
    const ethInputs = [{ state: marketState, risk }];
    tracked.push(btcPool, c.risk, c.marketState, btc.position, btc.record);
    const btcPage: RiskPage = {
      market: 0,
      side: "short",
      index: 0n,
      shard: btc.shard,
    };
    const openOrClose = async (buy: boolean, price: bigint) => {
      await mark(0, price);
      await reprice(btc, price, 2n);
      const ix = await order(
        buy,
        1n,
        price + (buy ? 1n : -1n),
        [1n],
        true,
        [btcPage],
        {
          crossMargin: claimant,
          nominees: [btc],
          structural: 2n,
          otherMarkets: ethInputs,
        },
      );
      await prepareTable(ix);
      await send(
        buy
          ? "open BTC beside flat ETH credit"
          : "close BTC with five atoms owed",
        [ix],
        [owner],
      );
    };
    const settleEth = (amount: bigint) =>
      buildV03ProfitPayment(
        { ...payInput, signer: owner, requested: amount, minimum: amount },
        { settlement, otherMarkets: btcInputs },
      );
    await openOrClose(true, 100n);
    await mark(0, 95n);
    await refuse(
      "ETH payment cannot bypass open BTC loss",
      [settleEth(6n)],
      [owner],
      6012,
    );
    await openOrClose(false, 95n);
    let current = await margin(claimant);
    assert.deepEqual(
      current.slots.map((s) => [s.market, s.q, s.trading]),
      [
        [0, 0n, -5n * scale],
        [1, 0n, 50n * scale],
      ],
    );
    assert.equal(current.cash, 96n);
    await refuse(
      "ETH payment cannot omit flat BTC debt",
      [payment(owner, 6n, 6n)],
      [owner],
      6027,
    );
    await refuse(
      "ETH payment cannot bypass flat BTC debt",
      [settleEth(6n)],
      [owner],
      6012,
    );
    const btcBefore = v.getSettlementShardDecoder().decode(await read(btcPool));
    const ethBefore = await sb(),
      cashBefore = await cash(),
      vaultBefore = await token(vault);
    const collect = extra(
      v.getCollectLossInstruction({ ...payInput, signer: payer }),
      [btcPool],
      [c.marketState, c.risk],
    );
    const walletBefore = await token(wallet);
    await refuse(
      "failed ETH minimum rolls back explicit BTC collection",
      [collect, settleEth(50n)],
      [owner],
      6035,
    );
    await send(
      "collect BTC debt and pay six ETH atoms atomically",
      [collect, settleEth(6n)],
      [owner],
    );
    current = await margin(claimant);
    const btcAfter = v.getSettlementShardDecoder().decode(await read(btcPool)),
      ethAfter = await sb(),
      cashAfter = await cash();
    assert.deepEqual(
      current.slots.map((s) => [s.market, s.q, s.trading]),
      [
        [0, 0n, 0n],
        [1, 0n, 44n * scale],
      ],
    );
    assert.deepEqual(
      [
        current.cash,
        btcAfter.poolSubatoms - btcBefore.poolSubatoms,
        ethAfter.poolSubatoms - ethBefore.poolSubatoms,
        btcAfter.dustSubatoms,
        ethAfter.dustSubatoms,
      ],
      [
        97n,
        5n * scale,
        -6n * scale,
        btcBefore.dustSubatoms,
        ethBefore.dustSubatoms,
      ],
    );
    assert.deepEqual(
      [
        cashAfter.activeAtoms - cashBefore.activeAtoms,
        cashAfter.settlementAtoms - cashBefore.settlementAtoms,
        cashAfter.feeAtoms,
        await token(vault),
        await token(wallet),
      ],
      [1n, -1n, cashBefore.feeAtoms, vaultBefore, walletBefore],
    );
    await main.flush();
    writeFileSync(
      dir + "/summary.json",
      serialized({
        stats: main.checks,
        claimant,
        btcBefore: btcBefore.poolSubatoms,
        ethBefore: ethBefore.poolSubatoms,
        btcAfter: btcAfter.poolSubatoms,
        ethAfter: ethAfter.poolSubatoms,
      }),
    );
    return;
  }
  const bundle = (withdrawAtoms: bigint) =>
    buildV03SettleAndWithdraw(
      { ...payInput, requested: 47n, minimum: 1n },
      { settlement },
      { owner, mint, vaultAuthority, vault, wallet, amount: withdrawAtoms },
      [{ id: 1, state: marketState, risk }],
    );
  const delegate = (flags: number) =>
    v.getSetDelegateInstruction({
      owner,
      margin: claimant,
      key: base.signer.address,
      expiry: BigInt(Math.floor(Date.now() / 1000)) + 1000n,
      flags,
    });
  await refuse(
    "outsider cannot spend market priority",
    [payment(base.signer, 3n, 3n)],
    [base.signer],
    6001,
  );
  await send("grant trading scope only", [delegate(1)], [owner]);
  await refuse(
    "trading delegation cannot settle",
    [payment(base.signer, 3n, 3n)],
    [base.signer],
    6001,
  );
  const oldPool = await sb();
  assert.equal(oldPool.poolSubatoms, 9n * scale + scale / 2n);
  await refuse(
    "insufficient funded pool",
    [payment(owner, 10n, 10n)],
    [owner],
    6035,
  );
  assert.equal((await currentRisk()).settlementStatus, 0);
  await send("grant explicit payment scope", [delegate(4)], [owner]);
  const ledgerBefore = await cash(),
    walletBefore = await token(wallet),
    vaultBefore = await token(vault);
  await send(
    "pay three atoms to claimant by delegate",
    [payment(base.signer, 3n, 3n)],
    [base.signer],
  );
  const paid = await margin(claimant),
    after = await sb(),
    ledgerAfter = await cash();
  assert.deepEqual(
    [paid.cash, paid.slots[0].trading, await token(wallet), await token(vault)],
    [101n, 47n * scale, walletBefore, vaultBefore],
  );
  assert.equal(oldPool.poolSubatoms - after.poolSubatoms, 3n * scale);
  assert.equal(after.dustSubatoms, oldPool.dustSubatoms);
  assert.deepEqual(
    [
      ledgerAfter.activeAtoms - ledgerBefore.activeAtoms,
      ledgerBefore.settlementAtoms - ledgerAfter.settlementAtoms,
    ],
    [3n, 3n],
  );
  // Consume the other six spendable atoms, leaving only half an atom of pool resources.
  await refuse(
    "late withdrawal above 107 reverts six-atom payment",
    bundle(108n),
    [owner],
    6012,
  );
  const walletBeforeBundle = await token(wallet),
    grossBeforeBundle = await token(vault);
  await send("atomic six-atom payment and withdrawal", bundle(6n), [owner]);
  assert.deepEqual(
    [
      (await margin(claimant)).cash,
      (await margin(claimant)).slots[0].trading,
      await token(wallet),
      await token(vault),
    ],
    [101n, 41n * scale, walletBeforeBundle + 6n, grossBeforeBundle - 6n],
  );
  assert.equal((await sb()).poolSubatoms, scale / 2n);
  await refuse(
    "zero spendable pool still healthy",
    [payment(owner, 1n, 1n)],
    [owner],
    6035,
  );
  assert.equal((await currentRisk()).settlementStatus, 0);
  await mark(1, 100n);
  await reprice(maker, 100n, 1n);
  await trade(false, 100n, true);
  const ip = getV03IsolatedDecoder(clearingSchema).decode(await read(position));
  assert.deepEqual(
    [ip.core.q, ip.core.basis, ip.cash],
    [-1n, -100n * scale, 30n],
  );
  const recordDefault = (withPage = true) =>
    extra(
      v.getRecordDefaultPendingInstruction({
        payer,
        domain,
        market,
        marketState,
        risk,
        margin: debtor,
        position,
        layout,
        record,
        evidence,
        epoch: 1n,
      }),
      [],
      withPage ? [pageKey] : [],
    );
  await mark(1, 130n);
  await refuse(
    "zero economic equity is not default",
    [recordDefault()],
    [],
    6033,
  );
  const common = {
    signer: payer,
    domain,
    market,
    marketState,
    risk,
    layout,
    ledger,
    margin: debtor,
    record,
  };
  await send("permissionless collect thirty backed atoms", [
    extra(v.getCollectLossInstruction(common), [position, pageKey, settlement]),
  ]);
  const collected = getV03IsolatedDecoder(clearingSchema).decode(await read(position));
  assert.deepEqual(
    [
      collected.cash,
      collected.core.q,
      collected.core.basis,
      collected.core.trading,
    ],
    [0n, -1n, -130n * scale, 0n],
  );
  await mark(1, 160n);
  assert.equal((await sb()).poolSubatoms, 30n * scale + scale / 2n);
  await refuse(
    "missing live cohort evidence",
    [recordDefault(false)],
    [],
    6022,
  );
  await refuse(
    "ordinary collection requires a confirmed deficit gate",
    [extra(v.getCollectLossInstruction(common), [position, pageKey])],
    [],
    6036,
  );
  const policy = await currentRisk();
  await refuse(
    "late error reverts restriction and evidence",
    [recordDefault(), payment(owner, 1n, 1n)],
    [owner],
    6020,
  );
  assert.equal(await h.read(evidence), null);
  await send("verify ETH default", [recordDefault()]);
  const observed = v.getDefaultCaseDecoder().decode(await read(evidence)),
    gated = await currentRisk();
  assert.deepEqual(
    [
      gated.settlementStatus,
      gated.defaultEpoch,
      gated.riskPolicyVersion,
      observed.position,
      observed.deficit,
    ],
    [1, 1n, policy.riskPolicyVersion + 1n, position, 30n * scale],
  );
  await refuse(
    "funded ETH cannot pay ordinary claim",
    [payment(owner, 1n, 1n)],
    [owner],
    6020,
  );
  const btc = makers[2],
    btcRoot = await root(owner.address, 24),
    btcPosition = await k("iso", e(btcRoot), c.mid, zero),
    btcRecord = await rec(btcPosition);
  await mark(0, 100n);
  await reprice(btc, 100n, 2n);
  const btcPage: RiskPage = {
    market: 0,
    side: "long",
    index: 0n,
    shard: await isolatedPositionShard(btcPosition, 0, 16, clearingSchema),
  };
  const btcMakerPage: RiskPage = {
    market: 0,
    side: "short",
    index: 0n,
    shard: btc.shard,
  };
  const staleCross = await order(true, 1n, 101n, [1n], true, [btcMakerPage], {
    crossMargin: claimant,
    nominees: [btc],
    structural: 2n,
    otherMarkets: [{ state: marketState, risk }],
  });
  await prepareTable(staleCross);
  await refuse(
    "flat ETH claim restricts dependent BTC risk",
    [staleCross],
    [owner],
    6020,
  );
  const close = await order(
    false,
    1n,
    99n,
    [1n],
    false,
    [btcPage, btcMakerPage],
    {
      isolatedMargin: btcRoot,
      isolatedPosition: btcPosition,
      nominees: [btc],
      structural: 2n,
    },
  );
  await prepareTable(close);
  await send("healthy independent BTC close", [close], [owner]);
  const walletAtClose = await token(wallet);
  const release = withWithdrawalAccounts(
    v.getReleasePositionCashInstruction({
      owner,
      domain,
      margin: btcRoot,
      position: btcPosition,
      layout: c.layout,
      record: btcRecord,
      ledger,
      amount: 9n,
    }),
    [{ id: 0, state: c.marketState, risk: c.risk }],
  );
  await send(
    "healthy independent BTC withdrawal",
    [
      release,
      v.getWithdrawInstruction({
        owner,
        domain,
        margin: btcRoot,
        ledger,
        mint,
        vaultAuthority,
        vault,
        wallet,
        amount: 9n,
      }),
    ],
    [owner],
  );
  assert.equal(await token(wallet), walletAtClose + 9n);
  assert.deepEqual(await currentRisk(), gated);
  const withdraw = withWithdrawalAccounts(
    v.getWithdrawInstruction({
      owner,
      domain,
      margin: claimant,
      ledger,
      mint,
      vaultAuthority,
      vault,
      wallet,
      amount: 1n,
    }),
    [{ id: 1, state: marketState, risk }],
  );
  await send(
    "withdraw unrelated funded cash with flat ETH claim",
    [withdraw],
    [owner],
  );
  assert.equal((await margin(claimant)).slots[0].trading, 41n * scale);
  const sweeps = await verifyInsuranceSweep(c, [
    claimant,
    position,
    evidence,
    risk,
    settlement,
  ]);
  await main.flush();
  writeFileSync(
    dir + "/summary.json",
    serialized({
      stats: main.checks,
      sweeps,
      claimant,
      position,
      evidence,
      deficit: observed.deficit,
      finalPool: (await sb()).poolSubatoms,
      finalDust: (await sb()).dustSubatoms,
    }),
  );
}

async function verifyInsuranceSweep(
  c: SettlementHarness,
  financial: Address[],
) {
  const {
    h,
    k,
    num,
    e,
    zero,
    mint,
    vault,
    vaultAuthority,
    domain,
    ledger,
    token,
    read,
  } = c;
  const markets = await Promise.all(
    [0, 1].map(async (id) => ({
      market: await k("market", num(id)),
      fees: await k("fee", num(id), zero),
      insurance: await k("ins", num(id)),
      insuranceVault: await k("ins_vault", num(id), e(mint)),
      insuranceAuthority: await k("ins_auth", num(id)),
    })),
  );
  const sweep = (id: number, dest = markets[id].insuranceVault) =>
    v.getSweepFeesInstruction({
      ...markets[id],
      domain,
      ledger,
      mint,
      vault,
      vaultAuthority,
      insuranceVault: dest,
    });
  const protectedBytes = () => Promise.all(financial.map(read));
  const beforeFinancial = await protectedBytes();
  const tracked = [
    vault,
    ledger,
    ...markets.flatMap((m) => [m.fees, m.insurance, m.insuranceVault]),
  ];
  const bytes = () => Promise.all(tracked.map(read));
  const beforeFailure = await bytes();
  await h.send(
    "portfolio settlement refuse another market insurance vault",
    [sweep(0, markets[1].insuranceVault)],
    [],
    "InvalidSeeds",
  );
  assert.deepEqual(await bytes(), beforeFailure);
  await h.send(
    "portfolio settlement roll back fee sweep on repeat",
    [sweep(0), sweep(0)],
    [],
    6009,
  );
  assert.deepEqual(await bytes(), beforeFailure);
  const result = [];
  for (const [id, market] of markets.entries()) {
    const fee = async () =>
      v.getFeeLaneDecoder().decode(await read(market.fees));
    const insurance = async () =>
      v.getMarketInsuranceDecoder().decode(await read(market.insurance));
    const old = await fee(),
      funded = (await insurance()).funded,
      oldLed = v.getCashLedgerDecoder().decode(await read(ledger));
    const source = await token(vault),
      dest = await token(market.insuranceVault);
    const other = await token(markets[1 - id].insuranceVault);
    const sum = old.protocolAtoms + old.insuranceAtoms;
    assert.equal(old.insuranceAtoms, sum / 4n);
    assert.equal(BigInt(old.insuranceCarry), sum % 4n);
    assert(old.insuranceAtoms > 0n);
    await h.send("portfolio settlement sweep actual fees " + id, [sweep(id)]);
    const next = await fee(),
      led = v.getCashLedgerDecoder().decode(await read(ledger));
    assert.deepEqual(
      [
        next.insuranceAtoms,
        next.protocolAtoms,
        next.insuranceCarry,
        next.sequence,
      ],
      [0n, old.protocolAtoms, old.insuranceCarry, old.sequence + 1n],
    );
    assert.deepEqual(
      [
        await token(vault),
        await token(market.insuranceVault),
        (await insurance()).funded,
      ],
      [
        source - old.insuranceAtoms,
        dest + old.insuranceAtoms,
        funded + old.insuranceAtoms,
      ],
    );
    assert.deepEqual(
      [
        led.activeAtoms,
        led.settlementAtoms,
        led.feeAtoms,
        await token(markets[1 - id].insuranceVault),
      ],
      [
        oldLed.activeAtoms,
        oldLed.settlementAtoms,
        oldLed.feeAtoms - old.insuranceAtoms,
        other,
      ],
    );
    assert.deepEqual(await protectedBytes(), beforeFinancial);
    const paid = await bytes();
    await h.send(
      "portfolio settlement reject empty accrued fees " + id,
      [sweep(id)],
      [],
      6009,
    );
    assert.deepEqual(await bytes(), paid);
    result.push({
      market: id,
      totalFees: sum,
      sourceBefore: source,
      insuranceBefore: dest,
      fundedBefore: funded,
    });
  }
  return result;
}
