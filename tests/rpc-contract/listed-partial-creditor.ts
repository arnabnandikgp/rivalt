import assert from 'node:assert/strict';
import type {Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {appendCoverage} from './coverage-provisioning.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';

export async function preparePartialCreditors(h: CanonicalHarness, setup: Awaited<ReturnType<typeof liquidityExecutionSetup>>,
  members: Map<Address, Address>) {
  const {root, guard, route, withCheckpoints} = executionTestHelpers(h,setup);
  const maker = setup.instances[0], trader = setup.roots[1], actor = setup.traderOwners[1];
  const makerLane = members.get(maker.capital)!;
  const initialCash = (await root(maker.capital)).cash;
  const withdrawal = sdk.getWithdrawFundedAccountInstruction({...setup.common,owner:maker.owner,margin:maker.capital,
    userToken:maker.token.address,quoteMint:setup.mint.address,guard:await guard(maker.capital),amount:initialCash-12_471n});
  await h.send('partial book maker withdraws idle collateral',await withCheckpoints(appendCoverage(withdrawal,[makerLane])),[maker.owner]);
  for (const [side,price] of [[0,58_000n],[1,60_000n]] as const) {
    setup.sourcePrices.btc=price*1_000_000n;
    await setup.qualify();
    const fill = await route({trader,actor,marketIndex:0,side,makers:[maker],lots:[1n],minimalMarkets:true});
    await h.send(side===0?'partial book opens second trader BTC':'partial book realizes second trader BTC profit',
      await withCheckpoints(appendCoverage(fill,[members.get(trader)!,makerLane])),[actor]);
  }
  const closed = (await root(trader)).positions[0];
  assert.deepEqual([closed.lots,closed.virtualScaled],[0n,1996n*1_000_000_000n]);
  assert.equal((await root(maker.capital)).cash,12_471n);
}
