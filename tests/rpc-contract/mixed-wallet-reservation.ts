import assert from 'node:assert/strict';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';

export async function mixedWalletReservation(h: CanonicalHarness, setup: Awaited<ReturnType<typeof liquidityExecutionSetup>>, place: boolean) {
  const trader = setup.roots[1], actor = setup.traderOwners[1], marketIndex = 1;
  const {guard, root} = executionTestHelpers(h, setup);
  const slot = await setup.slot();
  const state = await root(trader);
  const operation: sdk.OrderActionArgs = place
    ? {__kind:'Place', expectedId:1n, terms:{side:0, lots:1000n, limit:29_950n, feeBudget:6000n,
      startSlot:slot, expirySlot:slot + 2000n, trigger:0, threshold:0n, reduceOnly:false, generation:0n}}
    : {__kind:'Cancel', id:1n, version:1n, protectionGroup:false};
  const instruction = sdk.getManageAccountOrderInstruction({...setup.common,
    ...sdk.accountMarketMetas(setup.markets, [state], 1 << marketIndex), actor, margin:trader,
    guard:await guard(trader), marketIndex, operation});
  const required = sdk.requiredAccountMarkets([state], 1 << marketIndex);
  const prefix = [];
  for (const market of [0,1] as const) if (required & (1 << market)) prefix.push(await setup.checkpoint(market));
  await h.send(place ? 'mixed wallet place resting ETH order' : 'mixed wallet cancel resting ETH order',
    [...prefix, instruction], [actor]);
  const after = await root(trader);
  assert(place ? after.reserved > 0n : after.reserved === 0n, 'Resting order reservation');
  return after.reserved;
}
