/** Two solvent round trips in a fresh private market. No default authorization. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Instruction } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import * as v from "@rivalt/sdk/v03";
import * as unified from "@rivalt/sdk/unified";
import { buildPackedPlacement, buildPackedCancellation, packedOrderId, orderPagePda } from "@rivalt/sdk/packed-orders";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { getV03IsolatedDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { recoveryBank } from "./recovery-bank.js";
import { includeRegister, shards } from "./recovery-shadow.js";

export async function trial(c: SettlementHarness) {
  assert.equal(shards, 8);
  const id = 8;
  const { payer, read, ledger, mint, vault, domain } = c;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 1n, depth: 12n, shards, collateral: 1500n, balances: [201n, 201n, 201n],
  });
  const { A, B, C, maker, settlement, send } = f;
  const { market, marketState, risk, layout } = f.input(A);
  const participants = [A, B, C, maker];
  const buckets = participants.map((p) => p.shard);
  assert(new Set(buckets).size > 1);
  const counters = await marketFeeCounters(market);
  const vaultAuthority = await c.k("vault_auth", c.zero, c.zero);
  const initialVault = await c.token(vault);
  const initialWallet = await c.token(B.wallet.address);
  const initialLedger = await f.cl();
  const rows: object[] = [];
  const snapshots = recoveryBank(c, id);
  await snapshots.track(() => participants.map(p => p.position), settlement, risk, counters, [B.wallet.address]);

  async function check(label: string, claims: bigint[], pool: bigint, fees: bigint, returned: bigint, orders = 0) {
    const pol = getV03MarketRiskEntryDecoder(7).decode(await read(risk));
    const sb = v.getSettlementShardDecoder().decode(await read(settlement));
    const positions = await Promise.all(participants.map(async p =>
      getV03IsolatedDecoder(7).decode(await read(p.position))));
    const lots = positions.map(p => p.core.q);
    const perAtom = quoteUnits.perAtom;
    const actual = positions.map(({core: p}) => p.trading + p.funding);
    const cash = positions.map(p => p.cash);
    for (const [i, { core }] of positions.entries()) {
      assert("openOrders" in core);
      assert.equal(core.openOrders, i === 1 ? orders : 0);
      assert.equal(core.reservations > 0n, i === 1 && orders > 0);
    }
    const sum = (xs: bigint[]) => xs.reduce((a, b) => a + b, 0n);
    assert.equal(pol.settlementStatus, 0);
    assert.deepEqual(lots, [0n, 0n, 0n, 0n]);
    assert.deepEqual(actual, claims.map(x => x * perAtom));
    assert.equal(sum(actual), sb.poolSubatoms);
    assert.equal(sb.poolSubatoms, pool * perAtom);
    assert.equal(sb.dustSubatoms, 0n);
    const pending = sum(await Promise.all(counters.map(async key =>
      getFeeCounterDecoder().decode(await read(key)).pendingAtoms)));
    assert.equal(pending, fees);
    assert.equal(await c.token(B.wallet.address) - initialWallet, returned);
    assert.equal(await c.token(vault), initialVault - returned);
    assert.equal(sum(cash) + pool + pending + returned, 2103n);
    const cl = await f.cl();
    assert.equal(cl.activeAtoms, initialLedger.activeAtoms - pool - returned);
    assert.equal(cl.settlementAtoms, initialLedger.settlementAtoms + pool);
    assert.equal(cl.feeAtoms, initialLedger.feeAtoms);
    assert(initialVault - returned >= cl.activeAtoms + cl.feeAtoms + cl.settlementAtoms);
    await snapshots.capture();
    rows.push({ label, status: 0, epoch: pol.defaultEpoch, revision: pol.riskPolicyVersion,
      lots, claims, cash, pool, pending, returned, orders, reserved: positions[1].core.reservations });
  }

  const pay = async (amount: bigint) => includeRegister(await f.pay(B, amount), B.shard);
  const withdraw = (amount: bigint): Instruction =>
    v.getWithdrawInstruction({ owner: B.signer, domain, margin: B.margin, ledger, mint,
      vaultAuthority, vault, wallet: B.wallet.address, amount });
  const move = (amount: bigint) => v.getMoveIsolatedCashInstruction({
    owner: B.signer, margin: B.margin, position: B.position, amount, toPosition: false,
  });
  await f.reprice(1000n);
  await f.relay(A, B, 1000n);
  await f.reprice(990n);
  await f.relay(B, A, 990n);
  await check("flat debt", [-10n, 10n, 0n, 0n], 0n, 4n, 0n);
  await send("cash empty pool", [await pay(10n)], [B.signer], 6035);
  const release = withWithdrawalAccounts(v.getReleasePositionCashInstruction({
    owner: A.signer, domain, margin: A.margin, position: A.position, layout,
    record: A.record, ledger, amount: 1n,
  }), [{ id, state: marketState, risk, settlement }]);
  // Pay the debtor's released atom straight back into the same position.
  const restore = v.getMoveIsolatedCashInstruction({
    owner: A.signer, margin: A.margin, position: A.position, amount: 1n, toPosition: true,
  });
  await send("cash collect on release", [includeRegister(release, A.shard), restore], [A.signer]);
  await check("collected on release", [0n, 10n, 0n, 0n], 10n, 4n, 0n);
  await send("cash rollback", [await pay(4n), await pay(10n)], [B.signer], 6012);
  await check("rolled back", [0n, 10n, 0n, 0n], 10n, 4n, 0n);
  await send("cash partial", [await pay(4n)], [B.signer]);
  await check("partial", [0n, 6n, 0n, 0n], 6n, 4n, 0n);
  await send("cash complete", [await pay(6n), move(10n), withdraw(10n)], [B.signer]);
  await check("withdrawn", [0n, 0n, 0n, 0n], 0n, 4n, 10n);

  await f.reprice(980n);
  await f.relay(C, B, 980n);
  await f.reprice(970n);
  await f.relay(B, C, 970n);
  await check("second debt", [0n, 10n, -10n, 0n], 0n, 8n, 10n);
  const collect = v.getCollectLossInstruction({ ...f.input(C), signer: payer });
  await send("cash explicit collection", [includeRegister({
    ...collect, accounts: [...collect.accounts, ...[C.position, settlement].map(address =>
      ({address, role: AccountRole.WRITABLE}))],
  }, C.shard)]);
  await check("second collected", [0n, 10n, 0n, 0n], 10n, 8n, 10n);
  await send("cash second complete", [await pay(10n), move(10n), withdraw(10n)], [B.signer]);
  await check("second withdrawn", [0n, 0n, 0n, 0n], 0n, 8n, 20n);
  // Two independent resting orders keep a single otherwise empty position live.
  await f.refresh(100n);
  const [page] = await orderPagePda(B.margin, B.position, 0);
  await send("fund order rent", [getTransferSolInstruction({
    source: payer, destination: B.signer.address, amount: 60_000_000n,
  })]);
  await send("initialize packed page", [unified.getInitializeOrderPageInstruction({
    signer: B.signer, margin: B.margin, position: B.position, page, number: 0, readonlyWitnesses: [],
  })], [B.signer]);
  const signing = await c.k("sign", c.e(domain));
  const coverage = { traderPosition: B.position, pages: [] };
  const resting = { ...f.input(B), signer: B.signer };
  const ids: bigint[] = [];
  const flat = [0n, 0n, 0n, 0n];
  for (const index of [0, 1]) {
    const ix = await c.order(true, 1n, 101n, undefined, false, [], {
      marketId: id, nominees: [maker], isolatedMargin: B.margin,
      isolatedPosition: B.position, traderSigner: B.signer,
    });
    const route = v.getExecuteBestInstructionDataDecoder().decode(ix.data!).intent;
    const order = packedOrderId(route.expectedMarginSequence, index);
    ids.push(order);
    const place = await buildPackedPlacement({
      ...resting, signing, route, id: order, revision: 0n,
      terms: { explicit: false, reduceOnly: false, partial: false,
        trigger: 0, triggerPrice: 0n, limitPrice: 100_000_000n },
    }, coverage);
    // Only the first order changes the live projection.
    await send("cash reserve " + index, [index ? place : includeRegister(place, B.shard)], [B.signer]);
    await check("reserve " + index, flat, 0n, 8n, 20n, index + 1);
  }
  for (const [index, order] of ids.entries()) {
    const cancel = await buildPackedCancellation({ ...resting, id: order, revision: 1n }, coverage);
    await send("cash cancel " + index, [index ? includeRegister(cancel, B.shard) : cancel], [B.signer]);
    await check("cancel " + index, flat, 0n, 8n, 20n, 1 - index);
  }
  await c.main.flush();
  await snapshots.finalize();
  const tx = c.main.checks.filter(t => /individual (cash |relay )/.test(String(t.label))).map(t => ({
    label: String(t.label).split("individual ")[1], cu: t.computeUnits, keys: t.loadedAccounts,
    bytes: t.bytes, error: t.error,
  }));
  writeFileSync(c.dir + "/r05.json", c.serialized({ arm: "orders", buckets, rows, tx }) + "\n");
}
