import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { appendFileSync, writeFileSync } from "node:fs";
import {
  AccountRole,
  getAddressDecoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
  SYSTEM_PROGRAM_ADDRESS,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  TOKEN_PROGRAM_ADDRESS,
  getMintToInstruction,
} from "@solana-program/token";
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
import { fixtureKey } from "./harness.js";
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
  const normal = process.env.RIVALT_GPR_NORMAL;
  assert(
    normal === undefined ||
      ["release", "ordinary", "registered"].includes(normal),
  );
  const registered = !normal || normal === "registered";
  const registration = (instruction: Instruction) =>
    registered ? append(instruction, w(registry)) : instruction;
  const overlap = process.env.RIVALT_GPR_OVERLAP === "1";
  const word2 = Buffer.alloc(8);
  word2.writeBigUInt64LE(2n);
  const generation2 = await k("gpr_gen", e(market), word2);
  const paged = process.env.RIVALT_GPR_CENSUS === "1";
  const fractionalBudget = process.env.RIVALT_GPR_BUDGET_FRACTION === "1";
  if (fractionalBudget)
    assert(paged && process.env.RIVALT_GPR_BUDGET === "1" && !overlap);
  const scanKey = (epoch: Buffer) =>
    k("gpr_scan", e(market), epoch, e(payer.address));
  const scan = await scanKey(word),
    scan2 = await scanKey(word2);
  const evidence2 = await k("default_case", e(domain), mid, word2);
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
  let audit: ((label: string) => Promise<void>) | undefined;
  let audited = 0;
  const send = async (
    label: string,
    xs: Instruction[],
    signers: Keypair[] = [],
    err?: ExpectedInstructionError,
  ) => {
    await h.send("portfolio GPR " + label, xs, signers, err);
    if (audit) {
      await audit(label);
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
  const caseState = async (key = generation) => {
    const b = Buffer.from(await read(key));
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
  const peerOwner = await fixtureKey("gpr-independent-btc-trader"),
    peerWallet = await fixtureKey("gpr-independent-btc-wallet");
  const peerMargin = await c.root(peerOwner.address, 3404);
  const peerPosition = await k("iso", e(peerMargin), c.mid, zero),
    peerRecord = await c.rec(peerPosition);
  const peerMaker = c.makers[2],
    peerMarket = await k("market", c.mid),
    peerFees = await k("fee", c.mid, zero);
  const peerAccounts = async () => {
    if (!overlap) return { cash: 0n, fees: 0n };
    const [ip, maker, margin, fees] = await Promise.all([
      h.read(peerPosition),
      position(peerMaker.position),
      h.read(peerMargin),
      read(peerFees),
    ]);
    const pos = ip ? getV03IsolatedDecoder(clearingSchema).decode(ip) : null;
    const q = (pos?.core.q ?? 0n) + maker.core.q;
    assert.equal(q, 0n);
    const claims = [maker, ...(pos ? [pos] : [])].reduce(
      (n, { core: p }) => n - p.basis + p.trading + p.funding + p.checkpoint,
      0n,
    );
    assert.equal(claims, 0n);
    const lane = v.getFeeLaneDecoder().decode(fees);
    return {
      cash:
        maker.cash +
        (pos?.cash ?? 0n) +
        (margin ? getV03MarginDecoder(clearingSchema).decode(margin).cash : 0n),
      fees: lane.insuranceAtoms + lane.protocolAtoms,
    };
  };
  const peerStart = await peerAccounts();
  const initialRoots = await roots();
  audit = async (label) => {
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
      Promise.all(
        (overlap ? [generation, generation2] : [generation]).map((key) =>
          h.read(key),
        ),
      ),
      h.read(settlement),
      h.read(fees),
      h.read(risk),
    ]);
    const peer = await peerAccounts();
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

    const scale = quoteUnits.perAtom,
      price = (marketRisk?.price ?? 0n) * quoteUnits.perPriceSubatom;
    const index = marketRisk?.fundingIndex ?? 0n;
    if (process.env.RIVALT_GPR_INDEX_CAPTURE === "1" && marketRisk) {
      const sources = posData.flatMap((raw, ordinal) => {
        if (!raw) return [];
        const p = getV03IsolatedDecoder(clearingSchema).decode(raw);
        return [
          {
            source: posKeys[ordinal],
            kind:
              p.core.reservations > 0n
                ? "encumbered"
                : ordinal < 2
                  ? "maker"
                  : "isolated",
            q: p.core.q,
            basis: p.core.basis,
            checkpoint: p.core.checkpoint,
            trading: p.core.trading,
            funding: p.core.funding,
            cash: p.cash * scale + p.fundedRemainder,
          },
        ];
      });
      appendFileSync(
        c.dir + "/gpr-index-rows.jsonl",
        JSON.stringify({ label, market, price, index, sources }, (_, v) =>
          typeof v === "bigint" ? v.toString() : v,
        ) + "\n",
      );
    }
    let historicalClaims = 0n,
      impairment = 0n;
    let reserved = 0n,
      writeoff = 0n;
    for (const data of genData) {
      if (!data) continue;
      const gen = Buffer.from(data);
      reserved += gen.readBigUInt64LE(64);
      assert.equal(gen.readBigUInt64LE(72), 20n);
      writeoff += gen.readBigUInt64LE(72);
      const count = gen.readUInt32LE(80);
      for (let n = 0; n < count; n++) {
        const at = 84 + n * 81,
          face = gen.readBigUInt64LE(at + 64),
          right = gen.readBigUInt64LE(at + 72);
        impairment += face - right;
        if (gen[at + 80] === 0) historicalClaims += right;
      }
    }
    const poolUnits = resources?.poolSubatoms ?? 0n;
    assert.equal(sum(rows.map((p) => p.core.q)), 0n);
    assert.equal(
      bank.activeAtoms - initialLedger.activeAtoms,
      rootCash -
        initialRoots +
        sum(rows.map((p) => p.cash)) +
        peer.cash -
        peerStart.cash,
    );
    assert.equal(
      bank.feeAtoms - initialLedger.feeAtoms,
      (fee?.protocolAtoms ?? 0n) +
        (fee?.insuranceAtoms ?? 0n) +
        peer.fees -
        peerStart.fees,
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
      v.getListMarketInstruction({
        ...common,
        id,
        crossEligible: registered ? 2 : 0,
      }),
      ...(registered
        ? [
            ix("initialize_gpr_registry", [
              sig(payer.address, true),
              r(market),
              w(registry),
              r(SYSTEM_PROGRAM_ADDRESS),
            ]),
          ]
        : []),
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
      endLots: level.endLots ? (normal ? 8n : 4n) : 0n,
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
              longCap: normal ? 1n : 4n,
              shortCap: normal ? 1n : 4n,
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
    if (registered && base === c.makers[0]) {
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
        registration(bind),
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
        registration(
          v.getCreateIsolatedPositionInstruction({
            owner: signer,
            margin,
            market,
            position,
            subId: 0,
          }),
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
  const dormant: Address[] = [];
  if (process.env.RIVALT_GPR_FULL_REGISTRY === "1") {
    assert(paged && !process.env.RIVALT_GPR_MARK_PAIR);
    for (let i = 0; i < 4; i++) {
      const rootId = 3410 + i,
        margin = await c.root(owner.address, rootId);
      const pos = await k("iso", e(margin), mid, zero);
      const open = [
        v.getCreateMarginInstruction({
          owner,
          domain,
          margin,
          id: rootId,
          mode: 0,
        }),
        append(
          v.getCreateIsolatedPositionInstruction({
            owner,
            margin,
            market,
            position: pos,
            subId: 0,
          }),
          w(registry),
        ),
      ];
      if (i === 3) {
        const watched = [margin, pos, registry],
          snapshot = await before(watched);
        await send(
          "ninth registration rejected atomically",
          open,
          [owner],
          6011,
        );
        assert.deepEqual(await before(watched), snapshot);
      } else {
        dormant.push(pos);
        rootKeys.push(margin);
        posKeys.push(pos);
        await send("register dormant source " + i, open, [owner]);
      }
    }
  }
  const prepared = new Set<Address>();
  const nativeRouteAccounts = new Set<string>();
  const order = async (
    trader: typeof alice,
    maker: typeof debtor | (typeof debtor)[],
    buy: boolean,
    price: bigint,
    marketId = id,
    exact?: bigint[],
  ) => {
    const nominees = Array.isArray(maker) ? maker : [maker];
    const lots = BigInt(nominees.length);
    const pages: RiskPage[] = [];
    for (const shard of new Set([
      trader.shard,
      ...nominees.map((m) => m.shard),
    ]))
      for (const side of ["long", "short"] as const)
        for (const index of [-1n, 0n]) {
          const page = { market: marketId, shard, side, index },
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
      lots,
      lots * price + (buy ? 1n : -1n),
      exact,
      false,
      pages,
      {
        marketId,
        traderSigner: trader.signer,
        isolatedMargin: trader.margin,
        isolatedPosition: trader.position,
        nominees,
      },
    );
    const withRegistry =
      registered && marketId === id ? append(order, r(registry)) : order;
    const accountSet = withRegistry
      .accounts!.map((meta) => meta.address)
      .join(",");
    if (
      process.env.RIVALT_GPR_NATIVE_NORMAL !== "1" ||
      !nativeRouteAccounts.has(accountSet)
    ) {
      await c.prepareTable(withRegistry);
      nativeRouteAccounts.add(accountSet);
    }
    return withRegistry;
  };
  if (normal) {
    const registryStart = await h.read(registry);
    assert.equal(registryStart !== null, registered);
    if (process.env.RIVALT_GPR_NATIVE_NORMAL === "1") {
      const traders = [alice, bob],
        lanes = [debtor, freshMaker];
      await send(
        "fund native fee payers",
        traders.map((trader) =>
          getTransferSolInstruction({
            source: payer,
            destination: trader.signer.address,
            amount: 2_000_000n,
          }),
        ),
      );
      const { normalBursts } = await import("./gpr-normal-native.js");
      await normalBursts(
        c.dir,
        c.lookupTables,
        traders.map((t) => t.signer),
        registered ? registry : undefined,
        async () => {
          await mark(100n);
          const quotes = [];
          for (const lane of lanes) {
            const price = m.getPriceDecoder().decode(await read(lane.price));
            quotes.push(c.publish(lane, price.sequence, 100n));
          }
          await send(
            "refresh native burst quotes",
            quotes,
            lanes.map((lane) => lane.signer),
          );
        },
        (i, buy) =>
          order(traders[i], lanes[i], buy, 100n, id, buy ? undefined : [1n]),
        async (wave, buy) => {
          for (let i = 0; i < traders.length; i++) {
            const trader = await position(traders[i].position),
              maker = await position(lanes[i].position);
            assert.deepEqual(
              [
                trader.core.q,
                trader.cash,
                maker.core.q,
                trader.core.trading,
                maker.core.trading,
              ],
              [buy ? 1n : 0n, 149n - BigInt(wave), buy ? -1n : 0n, 0n, 0n],
            );
          }
          await audit!("concurrent normal fills");
        },
      );
      assert.deepEqual(await h.read(registry), registryStart);
      return;
    }
    let fills = 0;
    for (let repeat = 0; repeat < 3; repeat++) {
      for (const nominees of [[debtor], [debtor, freshMaker]]) {
        const count = nominees.length;
        for (const buy of [true, false]) {
          const exact = buy ? undefined : nominees.map(() => 1n);
          const label =
            "normal " +
            (buy ? "JIT open " : "explicit close ") +
            count +
            " trial " +
            repeat;
          await send(
            label,
            [await order(alice, nominees, buy, 100n, id, exact)],
            [alice.signer],
          );
          fills++;
          const trader = await position(alice.position);
          assert.deepEqual(
            [trader.cash, trader.core.q, trader.core.trading],
            [150n - BigInt(fills), buy ? BigInt(count) : 0n, 0n],
          );
          for (const source of nominees) {
            const state = await position(source.position);
            assert.deepEqual(
              [state.core.q, state.core.trading],
              [buy ? -1n : 0n, 0n],
            );
          }
        }
      }
    }
    assert.deepEqual(await h.read(registry), registryStart);
    assert.equal(await pool(), 0n);
    assert.equal(await status(), 0);
    assert.equal(await h.read(generation), null);
    writeFileSync(
      c.dir + "/gpr-result.json",
      c.serialized({
        normal,
        registry,
        audited,
        id,
        market,
        fills,
        makerIds: [debtor.id, freshMaker.id],
        fundedAfter: (await position(alice.position)).cash,
        redeemed: 0,
        withdrawn: 0,
        remaining: 0,
      }),
    );
    return;
  }
  const seal = (rows: Address[], second = false, resolved?: Address) =>
    ix(
      "seal_flat_generation",
      [
        sig(payer.address, true),
        r(domain),
        r(market),
        r(marketState),
        w(risk),
        r(second ? evidence2 : evidence),
        r(journal),
        w(settlement),
        r(ledger),
        w(registry),
        w(second ? generation2 : generation),
        r(SYSTEM_PROGRAM_ADDRESS),
        ...(paged ? [r(second ? scan2 : scan)] : []),
        ...(resolved ? [r(resolved)] : []),
        ...[...rows, ...dormant.filter((x) => !rows.includes(x))].map(w),
      ],
      second ? word2 : word,
    );
  const redeem = (who: typeof alice, source: Address, target = generation) =>
    ix("redeem_flat_generation", [
      sig(who.signer.address),
      r(domain),
      r(market),
      w(registry),
      w(target),
      w(ledger),
      w(who.margin),
      r(source),
    ]);
  if (process.env.RIVALT_GPR_MARK_PAIR === "1") {
    assert(!paged && !overlap);
    const byProfit = process.env.RIVALT_GPR_PROFIT_COMPARATOR === "1";
    const lossCase = process.env.RIVALT_GPR_LOSS_CASE;
    assert(
      lossCase === undefined ||
        lossCase === "skip" ||
        lossCase === "none" ||
        lossCase === "shortfall",
    );
    assert(!lossCase || !byProfit);
    const later = byProfit || lossCase === "skip";
    const chosen = later ? newAccount : bob,
      otherTrader = later ? bob : newAccount;
    const hedgeEntry = lossCase ? 201n : 200n;
    const shortfall = lossCase === "shortfall";
    const peek = process.env.RIVALT_GPR_PREVIEW === "1";
    assert(!shortfall || peek);
    const pairRole = await k(
      "role",
      zero,
      mid,
      Uint8Array.of(2),
      e(governance.address),
    );
    await send(
      "appoint independent emergency guardian",
      [
        v.getGrantRoleInstruction({
          ...common,
          role: pairRole,
          tag: 2,
          key: governance.address,
          expiry: 4_000_000_000n,
        }),
      ],
      [governance],
    );
    const units = quoteUnits.perAtom;
    const source = {
      ...common,
      margin: debtor.margin,
      position: debtor.position,
      record: debtor.record,
      evidence,
    };
    const link = await k("gpr_mark_pair", e(evidence));
    // The independent signer registered earlier than the long from 100.
    await send(
      "open profitable long",
      [await order(newAccount, debtor, true, 100n)],
      [newAccount.signer],
    );
    if (shortfall) {
      await send(
        "open second distressed lot",
        [await order(newAccount, debtor, true, 100n)],
        [newAccount.signer],
      );
    }
    await mark(hedgeEntry);
    await send(
      "publish hedge quote",
      [c.publish(freshMaker, 1n, hedgeEntry)],
      [freshMaker.signer],
    );
    await send(
      "open earlier registered hedge",
      [await order(bob, freshMaker, true, hedgeEntry)],
      [bob.signer],
    );
    if (lossCase === "none" || shortfall) {
      await send(
        "profitable owner voluntarily closes before default",
        [await order(newAccount, freshMaker, false, hedgeEntry)],
        [newAccount.signer],
      );
      assert.equal(
        (await position(newAccount.position)).core.trading,
        101n * units,
      );
      assert.equal((await position(freshMaker.position)).core.q, 0n);
    }
    if (lossCase) await mark(200n);
    const record = async (address: Address) =>
      v.getExecutionRecordDecoder().decode(await read(address));
    const tick = async (address: Address) => {
      const row = await record(address);
      assert.equal(row.indexed, 1);
      return riskPageAddress({
        market: id,
        shard: row.shard,
        side: row.side === 0 ? "long" : "short",
        index: row.pageId,
      });
    };
    const srcPage = await tick(debtor.record);
    await send("verify open bankruptcy", [
      append(
        v.getRecordDefaultPendingInstruction({ ...source, payer, epoch: 1n }),
        r(srcPage),
      ),
    ]);
    await send(
      "enter open recovery",
      [
        append(
          v.getEnterDefaultRecoveryInstruction({
            ...source,
            guardian: governance,
            role: pairRole,
          }),
          r(srcPage),
        ),
      ],
      [governance],
    );
    const observation = getV03MarketRiskEntryDecoder(clearingSchema).decode(
      await read(risk),
    ).sourceSequence;
    const expectedPreview = peek
      ? {
          evidence,
          observation: Number(observation),
          required: shortfall ? 2 : 1,
          eligible: lossCase === "none" ? 0 : lossCase ? 1 : 2,
          fallback: shortfall || lossCase === "none",
          closed: posKeys.map((key) =>
            Number(
              !shortfall &&
                lossCase !== "none" &&
                key === (lossCase ? newAccount.position : bob.position),
            ),
          ),
        }
      : undefined;
    if (peek) {
      const evaluate = (members: Address[], observed = observation) => {
        const data = Buffer.alloc(8);
        data.writeBigUInt64LE(observed);
        return ix(
          "preview_gpr_proportional",
          [
            domain,
            market,
            marketState,
            risk,
            evidence,
            journal,
            registry,
            ...members,
          ].map(r),
          data,
        );
      };
      const watched = [
        domain,
        market,
        marketState,
        risk,
        evidence,
        registry,
        generation,
        link,
        settlement,
        vault,
        ledger,
        ...posKeys,
        ...rootKeys,
      ];
      const initial = await before(watched);
      await send(
        "refuse incomplete proportional cohort",
        [evaluate(posKeys.slice(1))],
        [],
        6027,
      );
      await send(
        "refuse stale proportional cutoff",
        [evaluate(posKeys, observation - 1n)],
        [],
        6034,
      );
      await send("inspect whole-lot proportional cohort", [
        evaluate([...posKeys].reverse()),
      ]);
      assert.deepEqual(await before(watched), initial);
    }
    const pair = async (
      other: typeof bob,
      observed = observation,
      omit?: Address,
    ) => {
      const srcRecord = await record(debtor.record),
        otherRecord = await record(other.record);
      const buffer = Buffer.alloc(32);
      [
        observed,
        srcRecord.sequence,
        otherRecord.sequence,
        (await position(other.position)).core.generation,
      ].forEach((value, i) => buffer.writeBigUInt64LE(value, i * 8));
      const witnesses = posKeys.filter(
        (x) => x !== debtor.position && x !== other.position && x !== omit,
      );
      const ticks = new Set([srcPage, await tick(other.record)]);
      return ix(
        byProfit ? "close_gpr_profit_comparator" : "close_gpr_mark_pair",
        [
          sig(governance.address, true),
          r(domain),
          r(market),
          r(marketState),
          r(pairRole),
          r(risk),
          r(evidence),
          w(debtor.margin),
          w(debtor.position),
          r(layout),
          w(debtor.record),
          w(other.margin),
          w(other.position),
          w(other.record),
          r(journal),
          r(registry),
          w(link),
          r(SYSTEM_PROGRAM_ADDRESS),
          ...witnesses.map(r),
          r(debtor.lane),
          ...Array.from(ticks, w),
        ],
        buffer,
      );
    };
    const losingState = async () => {
      const row = await position(bob.position);
      const riskRecord = await record(bob.record);
      assert.equal(riskRecord.indexed, 1);
      assert.deepEqual(
        [row.cash, row.core.q, row.core.basis, row.core.trading],
        [149n, 1n, 201n * units, 0n],
      );
      return {
        cash: Number(row.cash),
        lots: Number(row.core.q),
        openAtCutoff: -1,
        realized: Number(row.core.trading),
        generation: Number(row.core.generation),
      };
    };
    if (lossCase === "none" || shortfall) {
      const rejected = await pair(bob);
      await c.prepareTable(rejected);
      const watched = [
        link,
        generation,
        registry,
        evidence,
        journal,
        fees,
        risk,
        ledger,
        vault,
        settlement,
        ...rootKeys,
        ...posKeys,
        debtor.record,
        bob.record,
        newAccount.record,
        freshMaker.record,
        srcPage,
        await tick(bob.record),
      ];
      assert.equal(await h.read(link), null);
      assert.equal(await h.read(generation), null);
      const initial = await before(watched);
      await send(
        shortfall
          ? "insufficient size refuses full-pair fallback"
          : "refuse sole losing opposite",
        [rejected],
        [governance],
        6040,
      );
      await send(
        "unresolved exposure prevents sealing",
        [seal(posKeys)],
        [],
        6036,
      );
      assert.deepEqual(await before(watched), initial);
      assert.equal(await status(), 2);
      const distressed = await position(debtor.position);
      assert.deepEqual(
        [
          distressed.cash,
          distressed.core.q,
          distressed.core.basis,
          distressed.core.trading,
        ],
        [80n, shortfall ? -2n : -1n, (shortfall ? -200n : -100n) * units, 0n],
      );
      assert.equal(await pool(), 0n);
      writeFileSync(
        c.dir + "/gpr-result.json",
        c.serialized({
          market,
          id,
          epoch: 1,
          units,
          audited,
          lossCase,
          unresolvedPair: true,
          redeemed: 0,
          withdrawn: 0,
          remaining: 0,
          debtorFunded: Number(distressed.cash),
          debtorLots: Number(distressed.core.q),
          deficitAtMark: shortfall ? 120 : 20,
          expectedPreview,
          settlementStatus: await status(),
          losingHedge: await losingState(),
        }),
      );
      return;
    }
    const accepted = await pair(chosen),
      refused = await pair(otherTrader);
    await c.prepareTable(accepted);
    await c.prepareTable(refused);
    const targets = [
      link,
      risk,
      ledger,
      settlement,
      ...rootKeys,
      ...posKeys,
      debtor.record,
      bob.record,
      newAccount.record,
      srcPage,
      await tick(bob.record),
      await tick(newAccount.record),
    ];
    const initial = await before(targets);
    const oldCash = (await position(chosen.position)).cash;
    await send(
      "refuse substituted counterparty",
      [refused],
      [governance],
      6040,
    );
    await send(
      "refuse omitted earlier competitor",
      [await pair(otherTrader, observation, chosen.position)],
      [governance],
      6027,
    );
    await send(
      "refuse stale pair observation",
      [await pair(chosen, observation - 1n)],
      [governance],
      6034,
    );
    // The wallet overdraws its margin after the valid pair, reverting both instructions.
    const rejectAfterPair = v.getWithdrawInstruction({
      owner,
      domain,
      vault,
      vaultAuthority,
      ledger,
      wallet,
      mint,
      margin: alice.margin,
      amount: 9999n,
    });
    await send(
      "late failure rolls back matched closure",
      [accepted, rejectAfterPair],
      [governance, owner],
      6009,
    );
    assert.deepEqual(await before(targets), initial);
    const protectedKeys = [bob.position, bob.record, bob.margin];
    const bobPage = await tick(bob.record);
    if (bobPage !== srcPage && bobPage !== (await tick(chosen.record)))
      protectedKeys.push(bobPage);
    const protectedBefore = lossCase ? await before(protectedKeys) : [];
    await send("selected common-mark closure", [accepted], [governance]);
    if (lossCase)
      assert.deepEqual(await before(protectedKeys), protectedBefore);
    const losingHedge = lossCase ? await losingState() : undefined;
    assert.equal((await position(chosen.position)).cash, oldCash);
    assert.equal((await position(chosen.position)).core.q, 0n);
    assert.equal(
      (await position(chosen.position)).core.trading,
      later ? 100n * units : 0n,
    );
    assert.equal((await position(otherTrader.position)).core.q, 1n);
    assert.equal((await position(debtor.position)).cash, 80n);
    assert.equal((await position(debtor.position)).core.trading, -100n * units);
    assert.equal(await pool(), 0n);
    await send("collect distressed funded cash", [
      append(
        v.getCollectLossInstruction({ ...source, signer: payer }),
        w(debtor.position),
        w(settlement),
      ),
    ]);
    assert.equal(await pool(), 80n * units);
    assert.equal((await position(debtor.position)).core.trading, -20n * units);
    await send(
      "remaining open exposure prevents flat seal",
      [seal(posKeys, false, link)],
      [],
      6012,
    );
    if (lossCase) await mark(hedgeEntry);
    await send(
      "remaining owner voluntarily closes hedge",
      [await order(otherTrader, freshMaker, false, hedgeEntry)],
      [otherTrader.signer],
    );
    if (lossCase) {
      const closed = await position(bob.position);
      assert.deepEqual(
        [closed.core.q, closed.core.trading, closed.cash],
        [0n, 0n, 148n],
      );
    }
    await send(
      "missing matched-close evidence refuses seal",
      [seal(posKeys)],
      [],
      6036,
    );
    await send("seal and reopen", [seal(posKeys, false, link)]);
    assert.deepEqual(await caseState(), [1n, 100n, 80n, 80n, 20n]);
    await send(
      "redeem old award",
      [redeem(newAccount, newAccount.position)],
      [newAccount.signer],
    );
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
          margin: newAccount.margin,
          amount: 80n,
        }),
      ],
      [owner],
    );
    assert.equal((await caseState())[3], 0n);
    writeFileSync(
      c.dir + "/gpr-result.json",
      c.serialized({
        market,
        id,
        epoch: 1,
        source: newAccount.position,
        destination: newAccount.margin,
        owner: owner.address,
        gross: 100,
        reserve: 80,
        deficit: 20,
        redeemed: 80,
        withdrawn: 80,
        remaining: 0,
        units,
        debtor: debtor.position,
        audited,
        lossCase,
        losingHedge,
        expectedPreview,
        markPair: {
          opposite: chosen.position,
          oppositeOwner: chosen.signer.address,
          evidence,
          ordinal: later ? 4 : 3,
          byProfit,
          realizedGain: later ? 100 : 0,
          mark: 200,
          cashBefore: oldCash,
          cashAfter: (await position(chosen.position)).cash,
        },
      }),
    );
    return;
  }
  const activeTraders = fractionalBudget
    ? [alice, newAccount, bob]
    : [alice, bob];
  for (const trader of activeTraders)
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
  for (const trader of activeTraders) {
    const price = fractionalBudget && trader === bob ? 151n : 150n;
    if (price === 151n) {
      await mark(price);
      await send(
        "reprice final individual close",
        [c.publish(debtor, 2n, price)],
        [debtor.signer],
      );
    }
    await send(
      "close long at " + price + " " + trader.position,
      [await order(trader, debtor, false, price)],
      [trader.signer],
    );
  }
  const firstGross = fractionalBudget ? 151n : 100n;
  const firstDebt = firstGross - 80n;
  const bobFace = fractionalBudget ? 51n : 50n;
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
    [-firstGross, 0n, 50n, bobFace],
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
    [-firstDebt, 0n, 50n, bobFace],
    [0n, 150n, 148n, 148n],
  );
  const stale = await order(newAccount, freshMaker, true, 150n);
  const watched = [
    ...positions,
    newAccount.position,
    registry,
    risk,
    settlement,
    ledger,
    generation,
  ];
  const runCensus = async (second: boolean) => {
    const job = second ? scan2 : scan,
      epoch = second ? word2 : word;
    const label = second ? "second" : "first";
    const begin = ix(
      "begin_flat_census",
      [
        sig(payer.address, true),
        r(domain),
        r(market),
        r(registry),
        r(marketState),
        r(risk),
        r(settlement),
        w(job),
        r(SYSTEM_PROGRAM_ADDRESS),
      ],
      epoch,
    );
    const close = ix("close_flat_census", [sig(payer.address, true), w(job)]);
    const members = [
      debtor,
      freshMaker,
      alice,
      bob,
      newAccount,
      ...dormant.map((position) => ({ position })),
    ];
    const visit = (at: number, sources: Address[]) =>
      ix(
        "visit_flat_census",
        [r(market), r(registry), w(job), ...sources.map(r)],
        Buffer.from([at]),
      );
    const budgetEnabled = process.env.RIVALT_GPR_BUDGET === "1";
    const prepareBudget = async (trial: number) => {
      const label = "budget " + trial;
      const nonce = Buffer.alloc(8);
      nonce.writeBigUInt64LE(BigInt(trial));
      const budget = await k("gpr_budget", e(job), nonce);
      const sponsors = [
        debtor.signer.address,
        freshMaker.signer.address,
        alice.signer.address,
        bob.signer.address,
        newAccount.signer.address,
        ...dormant.map(() => owner.address),
      ];
      const records = new Map<Address, Address>();
      await send(label + " begin", [
        ix(
          "begin_flat_budget",
          [
            sig(payer.address, true),
            r(job),
            r(market),
            r(settlement),
            w(budget),
            r(SYSTEM_PROGRAM_ADDRESS),
          ],
          nonce,
        ),
      ]);
      for (const claimant of new Set(sponsors)) {
        const record = await k("gpr_budget_owner", e(budget), e(claimant));
        records.set(claimant, record);
        await send(label + " open owner " + claimant, [
          ix(
            "open_flat_budget_owner",
            [
              sig(payer.address, true),
              w(budget),
              w(record),
              r(SYSTEM_PROGRAM_ADDRESS),
            ],
            Buffer.from(e(claimant)),
          ),
        ]);
      }
      const evaluate = ix("finish_flat_budget", [
        r(domain),
        r(market),
        r(job),
        r(registry),
        r(marketState),
        r(risk),
        r(settlement),
        w(budget),
      ]);
      const visit = (at: number, record: Address, source: Address) =>
        ix(
          "visit_flat_budget",
          [r(job), r(market), r(registry), w(budget), w(record), r(source)],
          Buffer.from([at]),
        );
      if (trial === 1) {
        const state = await read(budget);
        await send(label + " refuses premature result", [evaluate], [], 6027);
        await send(
          label + " refuses substituted source",
          [visit(0, records.get(sponsors[0])!, members[1].position)],
          [],
          6027,
        );
        await send(
          label + " refuses substituted owner",
          [visit(0, records.get(sponsors[1])!, members[0].position)],
          [],
          6001,
        );
        assert.deepEqual(await read(budget), state);
      }
      for (const [at, member] of members.entries()) {
        const row = visit(at, records.get(sponsors[at])!, member.position);
        await send(label + " row " + at, [row]);
        if (at === 0 && trial === 1)
          await send(label + " refuses replayed row", [row], [], 6023);
      }
      return async (staleDuringPass = false) => {
        const assets = [...watched, job];
        const prior = await before(assets);
        if (staleDuringPass) {
          await send(
            label + " detects mid-pass mutation",
            [evaluate],
            [],
            6023,
          );
          await send(label + " abort", [
            ix("abort_flat_budget", [sig(payer.address, true), w(budget)]),
          ]);
        } else {
          await send(label + " bounded final check", [evaluate]);
          const raw = Buffer.from(await read(budget));
          const gross = (second ? 160n : firstGross) * quoteUnits.perAtom;
          const backing = BigInt(second ? 140 : 80) * quoteUnits.perAtom;
          assert.equal(raw.readBigUInt64LE(80), gross);
          assert.equal(raw.readBigUInt64LE(88), backing);
          const faces = fractionalBudget
            ? [100n, 51n]
            : second
              ? [80n, 80n]
              : [50n, 50n];
          const assigned = faces.reduce(
            (sum, face) => sum + (face * quoteUnits.perAtom * backing) / gross,
            0n,
          );
          const residues = faces.reduce(
            (sum, face) =>
              sum + ((face * quoteUnits.perAtom * backing) % gross),
            0n,
          );
          assert.equal(raw.readBigUInt64LE(96), assigned);
          assert.equal(
            (raw.readBigUInt64LE(112) << 64n) + raw.readBigUInt64LE(104),
            residues,
          );
          if (fractionalBudget) {
            assert.equal(residues / gross, 1n);
            assert.equal(
              (100n * backing) / 151n - 2n * ((50n * backing) / 151n),
              1n,
            );
            const row = Buffer.from(await read(records.get(owner.address)!));
            assert.equal(row.readBigUInt64LE(72), 100n * quoteUnits.perAtom);
          }
          await send(
            label + " refuses repeated final check",
            [evaluate],
            [],
            6012,
          );
        }
        assert.deepEqual(await before(assets), prior);
        assert.equal(await status(), 2);
        await send(
          label + " retains owner records until reclaimed",
          [ix("close_flat_budget", [sig(payer.address, true), w(budget)])],
          [],
          6012,
        );
        for (const [claimant, record] of records) {
          await send(label + " reclaim owner " + claimant, [
            ix("close_flat_budget_owner", [
              sig(payer.address, true),
              w(budget),
              w(record),
            ]),
          ]);
          assert.equal(await h.read(record), null);
        }
        await send(label + " reclaim budget", [
          ix("close_flat_budget", [sig(payer.address, true), w(budget)]),
        ]);
        assert.equal(await h.read(budget), null);
      };
    };
    const pages = async (run: string) => {
      // Reconstruct progress from the signed account on every send, as a restarted worker must.
      for (;;) {
        const state = Buffer.from(await read(job));
        assert.equal(state[96], members.length);
        const next = state[97];
        if (next === members.length) {
          assert.equal(state.readBigUInt64LE(98), second ? 160n : firstGross);
          assert.equal(state.readBigUInt64LE(106), second ? 20n : firstDebt);
          return;
        }
        await send(run + " page " + next, [
          visit(
            next,
            members.slice(next, next + 2).map((x) => x.position),
          ),
        ]);
      }
    };
    await send(label + " begin census", [begin]);
    if (!second && !fractionalBudget) {
      const initial = await read(job);
      await send(
        "reject out-of-order page",
        [visit(2, [alice.position])],
        [],
        6023,
      );
      await send(
        "reject substituted source",
        [visit(0, [freshMaker.position, debtor.position])],
        [],
        6027,
      );
      await send(
        "reject duplicate on page",
        [visit(0, [debtor.position, debtor.position])],
        [],
        6008,
      );
      assert.deepEqual(await read(job), initial);
      await send("reject premature seal", [seal(posKeys)], [], 6027);
      assert.equal(await status(), 2);
      await send("preliminary page 0", [
        visit(0, [debtor.position, freshMaker.position]),
      ]);
      const acknowledged = await read(job);
      await send(
        "reject replayed page",
        [visit(0, [debtor.position, freshMaker.position])],
        [],
        6023,
      );
      assert.deepEqual(await read(job), acknowledged);
      await pages("preliminary");
      const priorBudget = budgetEnabled ? await prepareBudget(1) : undefined;
      const gated = await before([risk, settlement]);
      await send(
        "independent cash movement after census",
        [
          v.getMoveIsolatedCashInstruction({
            owner,
            margin: newAccount.margin,
            position: newAccount.position,
            amount: 1n,
            toPosition: false,
          }),
        ],
        [owner],
      );
      if (priorBudget) {
        // The last source changed after both passes. Only the financial seal rereads it.
        await priorBudget();
        const differingPasses = await prepareBudget(2);
        await differingPasses(true);
      }
      const changed = await before([...watched, job]);
      await send("refuse changed source at seal", [seal(posKeys)], [], 6023);
      assert.deepEqual(await before([...watched, job]), changed);
      assert.equal(await status(), 2);
      assert.equal(await h.read(generation), null);
      assert.deepEqual(await before([risk, settlement]), gated);
      await send(
        "foreign sponsor cannot close census",
        [ix("close_flat_census", [sig(bob.signer.address, true), w(job)])],
        [bob.signer],
        2001,
      );
      assert.deepEqual(await read(job), changed[changed.length - 1]);
      await send("discard stale census", [close]);
      assert.equal(await h.read(job), null);
      await send("restart first census", [begin]);
    }
    await pages(label);
    if (second) {
      // Different marks invalidate these cutoff terms. A fresh publication at identical terms can seal.
      await mark(321n);
      const state = await before([
        risk,
        settlement,
        generation,
        generation2,
        job,
      ]);
      await send(
        "refuse changed cutoff price",
        [seal(posKeys, true)],
        [],
        6023,
      );
      assert.deepEqual(
        await before([risk, settlement, generation, generation2, job]),
        state,
      );
      await send("discard stale second census", [close]);
      await send("restart second census", [begin]);
      await pages("refreshed second");
      const priorObservation = getV03MarketRiskEntryDecoder(
        clearingSchema,
      ).decode(await read(risk)).sourceSequence;
      await mark(321n);
      assert(
        getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk))
          .sourceSequence > priorObservation,
      );
    }
    if (budgetEnabled) await (await prepareBudget(second ? 4 : 3))();
    return close;
  };
  const closeFirst = paged ? await runCensus(false) : undefined;
  const saved = await before(watched);
  if (fractionalBudget) {
    await send(
      "exact-atom financial seal declines split awards",
      [seal(posKeys)],
      [],
      6000,
    );
    assert.deepEqual(await before(watched), saved);
    assert.equal(await status(), 2);
    assert.equal(await pool(), 80n * units);
    assert.equal(await h.read(generation), null);
    await send("reclaim fractional census rent", [closeFirst!]);
    writeFileSync(
      c.dir + "/gpr-result.json",
      c.serialized({
        id,
        market,
        units,
        audited,
        fractionalBudget: true,
        budgetExperiment: true,
        gross: 151,
        reserve: 80,
        deficit: 71,
        owner: owner.address,
        redeemed: 0,
        withdrawn: 0,
        remaining: 0,
      }),
    );
    return;
  }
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
  if (closeFirst) await send("reclaim first census rent", [closeFirst]);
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
  if (process.env.RIVALT_GPR_REDEMPTION_SNAPSHOT === "1") {
    const { captureRedemptionBook } =
      await import("./gpr-redemption-snapshot.js");
    await captureRedemptionBook(
      c.dir,
      mint,
      vault,
      ledger,
      generation,
      registry,
      [pay, redeem(bob, bob.position)],
    );
  }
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
  if (overlap) {
    await send(
      "open second generation at 160",
      [await order(newAccount, freshMaker, true, 160n)],
      [newAccount.signer],
    );
    await mark(320n);
    await send(
      "publish second gap",
      [c.publish(freshMaker, 3n, 320n)],
      [freshMaker.signer],
    );
    await send(
      "close second generation at 320",
      [await order(newAccount, freshMaker, false, 320n)],
      [newAccount.signer],
    );
    const second = {
      ...common,
      margin: freshMaker.margin,
      position: freshMaker.position,
      record: freshMaker.record,
      evidence: evidence2,
    };
    const old = await read(generation);
    assert.equal((await position(freshMaker.position)).cash, 140n);
    await send("verify second deficit and collect 140", [
      v.getRecordDefaultPendingInstruction({ ...second, payer, epoch: 2n }),
      append(
        v.getCollectLossInstruction({ ...second, signer: payer }),
        w(freshMaker.position),
        w(settlement),
      ),
    ]);
    // While the affected market remains pending, this unrelated signer only owns BTC.
    const held = await before([risk, settlement, generation, evidence2]);
    await send(
      "fund independent BTC wallet",
      [
        getTransferSolInstruction({
          source: payer,
          destination: peerOwner.address,
          amount: 80_000_000n,
        }),
        getCreateAccountInstruction({
          payer,
          newAccount: peerWallet,
          lamports: await h.rent(165),
          space: 165n,
          programAddress: TOKEN_PROGRAM_ADDRESS,
        }),
        getInitializeAccount3Instruction({
          account: peerWallet.address,
          mint,
          owner: peerOwner.address,
        }),
        getMintToInstruction({
          mint,
          token: peerWallet.address,
          mintAuthority: payer,
          amount: 100n,
        }),
      ],
      [peerWallet],
    );
    await send(
      "register independent BTC trader",
      [
        v.getCreateMarginInstruction({
          owner: peerOwner,
          domain,
          margin: peerMargin,
          id: 3404,
          mode: 0,
        }),
        v.getCreateIsolatedPositionInstruction({
          owner: peerOwner,
          margin: peerMargin,
          market: peerMarket,
          position: peerPosition,
          subId: 0,
        }),
        c.moveDeposit(peerOwner, peerWallet.address, peerMargin, 100n),
        v.getMoveIsolatedCashInstruction({
          owner: peerOwner,
          margin: peerMargin,
          position: peerPosition,
          amount: 100n,
          toPosition: true,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          layout: c.layout,
          margin: peerMargin,
          position: peerPosition,
          record: peerRecord,
        }),
      ],
      [peerOwner],
    );
    await send(
      "refresh BTC quote during other market default",
      [c.publish(peerMaker, 1n, 104n)],
      [peerMaker.signer],
    );
    const btc = {
      signer: peerOwner,
      position: peerPosition,
      margin: peerMargin,
      record: peerRecord,
      shard: await isolatedPositionShard(peerPosition, 0, 16, clearingSchema),
    };
    await send(
      "unrelated BTC trade during default",
      [await order(btc, peerMaker, true, 104n, 0)],
      [peerOwner],
    );
    await send(
      "unrelated BTC close during default",
      [await order(btc, peerMaker, false, 104n, 0)],
      [peerOwner],
    );
    await send(
      "unrelated BTC withdrawal during default",
      [
        v.getMoveIsolatedCashInstruction({
          owner: peerOwner,
          margin: peerMargin,
          position: peerPosition,
          amount: 98n,
          toPosition: false,
        }),
        v.getWithdrawInstruction({
          owner: peerOwner,
          domain,
          vault,
          vaultAuthority,
          ledger,
          wallet: peerWallet.address,
          mint,
          margin: peerMargin,
          amount: 98n,
        }),
      ],
      [peerOwner],
    );
    assert.equal(await c.token(peerWallet.address), 98n);
    assert.equal(await status(), 1);
    assert.deepEqual(
      await before([risk, settlement, generation, evidence2]),
      held,
    );
    await send(
      "enter second recovery",
      [
        v.getEnterDefaultRecoveryInstruction({
          ...second,
          guardian: owner,
          role,
        }),
      ],
      [owner],
    );
    const closeSecond = paged ? await runCensus(true) : undefined;
    await send("seal second cohort with first reserve outstanding", [
      seal([newAccount.position, ...positions], true),
    ]);
    assert.deepEqual(await read(generation), old);
    if (closeSecond) await send("reclaim second census rent", [closeSecond]);
    assert.deepEqual(await caseState(generation2), [2n, 160n, 140n, 140n, 20n]);
    assert.deepEqual(await caseState(), [1n, 100n, 80n, 40n, 20n]);
    await send(
      "wrong generation rejects old claimant",
      [redeem(bob, bob.position, generation2)],
      [bob.signer],
      6012,
    );
    await send(
      "redeem second generation first",
      [redeem(newAccount, newAccount.position, generation2)],
      [newAccount.signer],
    );
    assert.deepEqual(await read(generation), old);
    assert.equal((await caseState(generation2))[3], 0n);
  }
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
      paged,
      budgetExperiment: process.env.RIVALT_GPR_BUDGET === "1",
      ...(dormant.length ? { registrySize: posKeys.length } : {}),
      independentWithdrawal: overlap ? 98 : null,
      second: overlap
        ? { debtor: freshMaker.position, gross: 160, reserve: 140, deficit: 20 }
        : null,
      redeemed: overlap ? 220 : 80,
      remaining: 0,
      withdrawn: 40,
      newProfit: 10,
      units,
      debtor: debtor.position,
      audited,
    }),
  );
}
