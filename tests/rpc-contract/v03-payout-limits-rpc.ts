/** PAY02/05/06 and BK14. All claims originate in actual signed fills. */
import assert from "node:assert/strict";
import { buildV03SettleAndWithdraw } from "@rivalt/sdk/v03-execution";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyPayoutLimits(c: SettlementHarness) {
  const dollar = 1_000_000n,
    lots = 100_000n,
    target = 10_000_000n * dollar;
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
    cl,
    keys,
  } = await createCounterpartyFixture(c, 4, target);
  const { vault, vaultAuthority, mint, token } = c;
  const flat = [0n, 0n, 0n],
    opened = [lots, -lots, 0n],
    replaced = [0n, -lots, lots];
  const checkFullVault = async () => {
    const l = await cl();
    assert.equal(l.activeAtoms + l.feeAtoms + l.settlementAtoms, target);
    assert.equal(await token(vault), target + 7n);
  };
  await checkFullVault();
  await inspect("fully allocated ten million", 0n, 0n, balances, flat, flat);
  await relay(A, B, 100_000n);
  const start = [1_002_100_000n, 1_001_980_000n, balances[2]];
  await inspect("A and B open", 0n, 4n * dollar, start, opened, flat);
  await reprice(105_000n);
  await relay(C, A, 105_000n);
  const closed = [1000n * dollar, start[1], 1_051_980_000n],
    creditA = [500n * dollar, 0n, 0n],
    firstFees = 8_200_000n;
  await inspect(
    "five hundred eligible with no pool",
    0n,
    firstFees,
    closed,
    replaced,
    creditA,
  );
  await send(
    "gross vault cannot pay one atom",
    [pay(A, 500n * dollar, false, 1n)],
    [A.signer],
    6035,
  );
  await send(
    "zero minimum leaves claim intact",
    [pay(A, 500n * dollar, false, 0n)],
    [A.signer],
  );
  await inspect("no funded payout", 0n, firstFees, closed, replaced, creditA);
  await reprice(103_500n);
  await collect(B);
  const collected = [closed[0], 651_980_000n, closed[2]];
  await inspect(
    "350 actually collected",
    350n * dollar,
    firstFees,
    collected,
    replaced,
    creditA,
  );
  await reprice(105_000n);
  await checkFullVault();
  await send(
    "minimum one atom over scarce pool",
    [pay(A, 500n * dollar, false, 350n * dollar + 1n)],
    [A.signer],
    6035,
  );
  await send(
    "fund 350 of 500",
    [pay(A, 500n * dollar, false, 350n * dollar)],
    [A.signer],
  );
  const partial = [1350n * dollar, collected[1], collected[2]],
    unpaid = [150n * dollar, 0n, 0n];
  await inspect("150 remains unpaid", 0n, firstFees, partial, replaced, unpaid);
  await send(
    "repeat cannot draw twice",
    [pay(A, 150n * dollar)],
    [A.signer],
    6035,
  );
  await collect(B);
  const rest = [partial[0], 501_980_000n, partial[2]];
  await inspect(
    "recovered remaining 150",
    150n * dollar,
    firstFees,
    rest,
    replaced,
    unpaid,
  );
  await send("pay remaining 150", [pay(A, 150n * dollar)], [A.signer]);
  const restored = [1500n * dollar, rest[1], rest[2]];
  await inspect(
    "first claim fully paid",
    0n,
    firstFees,
    restored,
    replaced,
    flat,
  );
  await reprice(110_000n);
  await collect(B);
  const backing = [restored[0], 1_980_000n, restored[2]];
  await inspect(
    "500 backs the partial-close test",
    500n * dollar,
    firstFees,
    backing,
    replaced,
    flat,
  );
  await send(
    "profitable open position has no payable claim",
    [pay(C, 500n * dollar, true, 1n)],
    [C.signer],
    6012,
  );
  await relay(A, C, 110_000n, false, 40_000n);
  const remaining = [40_000n, -lots, 60_000n],
    cash = [1_499_120_000n, backing[1], 1_051_100_000n],
    actualFees = 9_960_000n;
  await inspect(
    "40 percent close realizes 200",
    500n * dollar,
    actualFees,
    cash,
    remaining,
    [0n, 0n, 200n * dollar],
  );
  await send(
    "one atom over realized credit is ineligible",
    [pay(C, 500n * dollar, true, 200n * dollar + 1n)],
    [C.signer],
    6012,
  );
  const bundle = (withdraw: bigint) =>
    buildV03SettleAndWithdraw(
      { ...input(C), requested: 500n * dollar, minimum: 200n * dollar },
      { settlement, position: C.position, pages: [keys[2]] },
      {
        owner: C.signer,
        mint,
        vault,
        vaultAuthority,
        wallet: C.wallet.address,
        amount: withdraw,
      },
      [{ id, state: marketState, risk }],
      { amount: withdraw, pages: [keys[2]] },
    );
  const capacity = 591_100_000n;
  await send(
    "one atom over post-payment capacity reverts all",
    bundle(capacity + 1n),
    [C.signer],
    6012,
  );
  await inspect(
    "failed withdrawal restores the 200 claim",
    500n * dollar,
    actualFees,
    cash,
    remaining,
    [0n, 0n, 200n * dollar],
  );
  await send("pay 200 release and withdraw to exact IM", bundle(capacity), [
    C.signer,
  ]);
  await inspect(
    "300 open gain remains ineligible",
    300n * dollar,
    actualFees,
    [cash[0], cash[1], 660n * dollar],
    remaining,
    flat,
  );
  assert.equal(await token(C.wallet.address), capacity);
  await send(
    "remaining open gain cannot be paid",
    [pay(C, 300n * dollar, true, 1n)],
    [C.signer],
    6012,
  );
  await save();
}
