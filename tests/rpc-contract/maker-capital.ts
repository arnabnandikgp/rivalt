import assert from "node:assert/strict";
import { address, type Address, type Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as u from "@rivalt/sdk/unified";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { riskPageAddress, type RiskPage } from "@rivalt/sdk/v03-preparation";
import { unifiedJournal } from "../../packages/indexer/src/unified-replay.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyMakerCapital(
  c: SettlementHarness,
  pages: RiskPage[],
  reconcile: (label: string) => Promise<unknown>,
) {
  const {
    h,
    read,
    main,
    k,
    mid,
    zero,
    layout,
    domain,
    risk,
    marketState,
    ledger,
    makers,
    payer,
    owner,
    order,
  } = c;
  const [m, other] = makers;
  const budget = await k("exposure_cap", mid, zero);
  const market = await k("market", mid);
  for (const page of pages)
    if (!(await h.read(await riskPageAddress(page)))) await c.prepare(page);
  const oldPage = await riskPageAddress(pages[4]);
  const newPage = await riskPageAddress(pages[1]);
  const counters = await marketFeeCounters(market);
  const position = async () =>
    u.getIsolatedDecoder().decode(await read(m.position));
  const root = async () => u.getMarginDecoder().decode(await read(m.margin));
  const record = async () =>
    u.getExecutionRecordDecoder().decode(await read(m.record));
  const tracked = [
    m.margin,
    m.position,
    m.lane,
    m.record,
    other.position,
    other.record,
    other.lane,
    budget,
    ledger,
    c.vault,
    ...counters,
    ...(await Promise.all(pages.map(riskPageAddress))),
  ];
  async function refuse(
    label: string,
    instructions: Instruction[],
    signer: Keypair,
    error: number,
  ) {
    const before = await Promise.all(tracked.map(read));
    await h.send(label, instructions, [signer], error);
    assert.deepEqual(await Promise.all(tracked.map(read)), before, label);
  }
  async function adjust(
    amount: bigint,
    toLane: boolean,
    includeDest = true,
    signer = m.signer,
  ) {
    const ix = u.getAdjustMakerCapitalInstruction({
      owner: signer,
      domain,
      registration: m.registration,
      margin: m.margin,
      lane: m.lane,
      position: m.position,
      budget,
      layout,
      record: m.record,
      amount,
      toLane,
      expectedMarginSequence: (await root()).sequence,
      expectedRecordSequence: (await record()).sequence,
    });
    return {
      ...ix,
      accounts: [
        ...ix.accounts!,
        ...(!toLane
          ? [marketState, risk].map((address) => ({
              address,
              role: 0 as const,
            }))
          : []),
        ...[oldPage, ...(includeDest ? [newPage] : [])].map((address) => ({
          address,
          role: 1 as const,
        })),
      ],
    };
  }
  await h.send(
    "route maker capital opening trade",
    [
      await order(true, 1n, 99n, [1n], false, [pages[0], pages[4]], {
        nominees: [m],
      }),
    ],
    [owner],
  );
  const before = await position();
  assert.equal(before.core.q, -1n);
  const startingCash = before.cash;
  assert.equal((await root()).cash, 0n);
  await reconcile("maker opened");
  const mark = u.getMarketRiskEntryDecoder().decode(await read(risk));
  // Native schema 7 has 1e6 external price subatoms per quote atom.
  const scale = 1_000_000n;
  const ceil = (x: bigint, y: bigint) => (x + y - 1n) / y;
  const markLoss = ceil(mark.price - 98n * scale, scale);
  const required =
    markLoss +
    ceil(mark.price * BigInt(mark.initialBps), 10000n * scale) +
    ceil(mark.price * 200n, 10000n * scale);
  const removable = startingCash - required;
  const release = await adjust(removable, false);
  await refuse(
    "maker release missing destination page",
    [await adjust(removable, false, false)],
    m.signer,
    6022,
  );
  await refuse(
    "maker release above admission",
    [await adjust(removable + 1n, false)],
    m.signer,
    6012,
  );
  await refuse(
    "atomic maker release rolled back by stale sequence",
    [release, release],
    m.signer,
    6023,
  );
  await h.send("release live maker principal", [release], [m.signer]);
  assert.equal((await position()).cash, required);
  assert.equal((await root()).cash, removable);
  assert.deepEqual((await position()).core, before.core);
  await reconcile("maker live release");
  await refuse("stale maker capital instruction", [release], m.signer, 6023);
  await h.send(
    "add live maker collateral",
    [await adjust(removable, true)],
    [m.signer],
  );
  assert.equal((await position()).cash, startingCash);
  await reconcile("maker live top-up");

  const unwind = (signer: Keypair, buy = true, size = 1n, cap = 120n) =>
    order(buy, size, cap, [size], false, [pages[4], pages[2]], {
      traderSigner: signer,
      isolatedPosition: m.position,
      isolatedMargin: m.margin,
      nominees: [other],
      unwind: m,
    });
  await h.send(
    "reprice willing recovery maker",
    [c.publish(other, 1n, 96n)],
    [other.signer],
  );
  await refuse(
    "route recovery-only delegate required",
    [await unwind(owner)],
    owner,
    6025,
  );
  await h.send(
    "assign recovery delegate",
    [
      u.getSetDelegateInstruction({
        owner: m.signer,
        margin: m.margin,
        key: owner.address,
        expiry: BigInt(Math.floor(Date.now() / 1000)) + 2400n,
        flags: 8,
      }),
    ],
    [m.signer],
  );
  await refuse(
    "recovery delegate cannot release capital",
    [await adjust(1n, false, true, owner)],
    owner,
    2001,
  );
  await refuse(
    "route unwind cannot reverse",
    [await unwind(owner, true, 2n)],
    owner,
    6020,
  );
  await refuse(
    "route unwind cannot increase",
    [await unwind(owner, false, 1n, 1n)],
    owner,
    6020,
  );
  const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
  await h.send("rotate original producer on private bank", [
    {
      programAddress: loader,
      accounts: [
        { address: m.programData, role: 1 },
        { address: payer.address, role: 2 },
        { address: owner.address, role: 0 },
      ],
      data: Buffer.from([4, 0, 0, 0]),
    },
  ]);
  await refuse(
    "route rejected stale source approval",
    [
      await order(false, 1n, 1n, [1n], false, [pages[0], pages[4]], {
        nominees: [m],
      }),
    ],
    owner,
    6015,
  );
  const recovery = await unwind(owner);
  assert(
    !recovery.accounts!.some((a) =>
      [m.producer, m.programData, m.price, m.book].includes(
        a.address as Address,
      ),
    ),
  );
  const sourceDepth = await read(m.lane);
  await h.send(
    "route maker unwind after producer rotation",
    [recovery],
    [owner],
  );
  await main.flush();
  const receipt = main.checks.find(
    (x) => x.label === "route maker unwind after producer rotation",
  )!;
  const tx = await main.rpc.call("getTransaction", [
    receipt.signature,
    {
      commitment: "finalized",
      maxSupportedTransactionVersion: 1,
      encoding: "json",
    },
  ]);
  const journal = await unifiedJournal(tx);
  assert.equal(journal.length, 1);
  assert.equal((journal[0].body as { policy: number }).policy, 3);
  assert.deepEqual(await read(m.lane), sourceDepth);
  assert.equal((await position()).core.q, 0n);
  const claim = (await position()).core.trading;
  assert(claim > 0n);
  await reconcile("maker unwind");
  const common = {
    owner: m.signer,
    budget,
    registration: m.registration,
    margin: m.margin,
    lane: m.lane,
    position: m.position,
  };
  await refuse(
    "positive claim prevents retirement",
    [u.getRetireMakerLaneInstruction(common)],
    m.signer,
    6012,
  );
  await h.send(
    "release flat principal and retain claim",
    [u.getReleaseFlatMakerCapitalInstruction(common)],
    [m.signer],
  );
  assert.equal((await root()).cash, startingCash - 1n);
  assert.equal((await position()).cash, 0n);
  assert.equal((await position()).core.trading, claim);
  assert.equal(u.getMakerLaneDecoder().decode(await read(m.lane)).active, 2);
  await refuse(
    "claim-only lane cannot release twice",
    [u.getReleaseFlatMakerCapitalInstruction(common)],
    m.signer,
    6012,
  );
  await reconcile("claim ownership after principal release");
  // The other short closes against the original trader. It owes the exact
  // historical gain left on the first maker, funded only by collection.
  await h.send(
    "reprice counterparty to original entry",
    [c.publish(other, 2n, 98n)],
    [other.signer],
  );
  await h.send(
    "route close counterparty at 98",
    [
      await order(false, 1n, 90n, [1n], false, [pages[0], pages[2]], {
        nominees: [other],
      }),
    ],
    [owner],
  );
  const shard = await k("settle", mid, zero);
  const debtPosition = u
    .getIsolatedDecoder()
    .decode(await read(other.position));
  assert.equal(debtPosition.core.q, 0n);
  assert.equal(debtPosition.core.trading, -claim);
  const balance = u.getCashLedgerDecoder().decode(await read(ledger));
  const postSettle = u.getSettlementShardDecoder().decode(await read(shard));
  const otherRoot = u.getMarginDecoder().decode(await read(other.margin));
  const debit = u.getAdjustMakerCapitalInstruction({
    owner: other.signer,
    domain,
    registration: other.registration,
    margin: other.margin,
    lane: other.lane,
    position: other.position,
    budget,
    layout,
    record: other.record,
    amount: 10n,
    toLane: false,
    expectedMarginSequence: otherRoot.sequence,
    expectedRecordSequence: u
      .getExecutionRecordDecoder()
      .decode(await read(other.record)).sequence,
  });
  const dueAccounts = [
    { address: marketState, role: 0 as const },
    { address: risk, role: 0 as const },
    { address: ledger, role: 1 as const },
  ];
  await refuse(
    "debt release without settlement account",
    [{ ...debit, accounts: [...debit.accounts!, ...dueAccounts] }],
    other.signer,
    6027,
  );
  await h.send(
    "collect debt and release maker principal",
    [
      {
        ...debit,
        accounts: [
          ...debit.accounts!,
          ...dueAccounts,
          { address: shard, role: 1 },
        ],
      },
    ],
    [other.signer],
  );
  assert.equal(
    u.getIsolatedDecoder().decode(await read(other.position)).core.trading,
    0n,
  );
  assert.equal(u.getMarginDecoder().decode(await read(other.margin)).cash, 10n);
  assert.equal(
    u.getIsolatedDecoder().decode(await read(other.position)).cash,
    debtPosition.cash - 12n,
  );
  const after = u.getCashLedgerDecoder().decode(await read(ledger));
  assert.equal(after.activeAtoms, balance.activeAtoms - 2n);
  assert.equal(after.settlementAtoms, balance.settlementAtoms + 2n);
  assert.equal(
    u.getSettlementShardDecoder().decode(await read(shard)).poolSubatoms -
      postSettle.poolSubatoms,
    claim,
  );
  const pay = u.getSettleProfitInstruction({
    signer: m.signer,
    domain,
    market,
    marketState,
    risk,
    layout,
    ledger,
    margin: m.margin,
    record: m.record,
    requested: 2n,
    minimum: 2n,
  });
  await h.send(
    "owner collects historical claim on original lane",
    [
      {
        ...pay,
        accounts: [
          ...pay.accounts!,
          { address: m.position, role: 1 },
          { address: shard, role: 1 },
        ],
      },
    ],
    [m.signer],
  );
  assert.equal((await position()).core.trading, 0n);
  assert.equal((await position()).cash, 2n);
  const assignment = u
    .getExposureBudgetDecoder()
    .decode(await read(budget)).assigned;
  await h.send(
    "retire settled claim-only lane",
    [u.getRetireMakerLaneInstruction(common)],
    [m.signer],
  );
  assert.equal((await position()).closed, 1);
  assert.equal((await root()).cash, startingCash + 1n);
  assert.equal(
    u.getExposureBudgetDecoder().decode(await read(budget)).assigned,
    assignment,
  );
  await reconcile("retired maker after late payout");
}
