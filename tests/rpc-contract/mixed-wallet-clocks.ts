import assert from 'node:assert/strict';
import {getMarginAccountDecoder} from '@rivalt/sdk';
import {setTimeout as delay} from 'node:timers/promises';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';

export type ClockArm = 'coordinated' | 'independent';
type Setup = Awaited<ReturnType<typeof liquidityExecutionSetup>>;

// Both arms see the same exogenous path at the same scheduled times.
// Each maker pair is an internal operator with one instance per market.
const ticks = [
  {at: 650, btc: 60_003n, eth: 29_998n},
  {at: 3150, btc: 59_997n, eth: 30_002n},
  {at: 5650, btc: 60_002n, eth: 30_001n},
];
export const halfSpread = 10n;
export async function runMarketClocks(h: CanonicalHarness, setup: Setup, arm: ClockArm, elapsed: () => number) {
  const tasks: {at: number; operator?: number; tick?: typeof ticks[number]}[] =
    ticks.map(tick => ({at:tick.at, tick}));
  if (arm === 'independent') {
    for (const [operator, period] of [1150, 1550, 1950, 2350].entries()) {
      for (let at = 820 + operator * 170; at <= 7700; at += period) tasks.push({at, operator});
    }
  }
  for (const task of tasks.sort((a,b) => a.at - b.at)) {
    await delay(Math.max(0, task.at - elapsed()));
    if (task.tick) {
      setup.sourcePrices.btc = task.tick.btc * 1_000_000n;
      setup.sourcePrices.eth = task.tick.eth * 100_000n;
      await setup.freshSources();
      if (arm === 'coordinated') {
        const all = setup.instances.map((_,index) => index);
        await h.send('mixed coordinated makers', await setup.repriceInstructions(all), [setup.updater]);
      }
    } else {
      const operator = task.operator!;
      await h.send('mixed independent maker ' + operator,
        await setup.repriceInstructions([operator, operator + 4]), [setup.updater]);
    }
  }
}

export async function economicBoundary(setup: Setup, h: CanonicalHarness) {
  const markets = await Promise.all([setup.marketState(0), setup.marketState(1)]);
  const makers = await Promise.all(setup.instances.map(async maker => {
    const root = getMarginAccountDecoder().decode((await h.read(maker.capital))!);
    const index = setup.markets.indexOf(maker.market);
    assert(index >= 0);
    return {capital: maker.capital, price:maker.price, market:index, cash:root.cash, position:root.positions[index]};
  }));
  return {markets, makers};
}
