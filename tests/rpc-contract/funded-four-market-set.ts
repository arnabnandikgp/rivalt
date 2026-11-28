import assert from 'node:assert/strict';
import {AccountRole} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import {prepareFundedListing} from './sealed-market-opening.js';
import {listedOrderBuilder} from './listed-execution.js';
import {fourMarketRecovery} from './four-market-recovery.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;
type Listing=Awaited<ReturnType<typeof prepareFundedListing>>;

export async function qualifyFourMarketSet(h:CanonicalHarness,rpc:Pick<sdk.UserRpc,'call'>,setup:Setup,settle:boolean,checkReflection=false) {
  const {venue,traderOwner:actor}=setup,[trader]=setup.roots;
  const sol=await prepareFundedListing(h,rpc,setup,'SOL',2,150n,1);
  const fourth=await prepareFundedListing(h,rpc,setup,'ALT',258,250n,4);
  assert.equal(new Set([...sol.capitals,...fourth.capitals]).size,6);
  await setup.qualify();
  const activate=sdk.getActivateLiquidityInstruction(setup.safetyCommon);
  await h.send('four markets refuse reversed listing order',[activate,fourth.opening,sol.opening],[],sdk.CLEARING_ERROR__PROFILE);
  assert.equal(await h.read(sol.directory),null);
  assert.equal(await h.read(fourth.book),null);
  await h.send('four markets seal at launch',[activate,sol.opening,fourth.opening]);
  const directory=sdk.getListedVenueDecoder().decode((await h.read(sol.directory))!);
  assert.deepEqual([directory.count,directory.markets],[2,[2,258,0,0,0,0]]);
  async function sample() {
    await setup.sample();
    await sol.sampleActive();
    await fourth.sampleActive();
  }
  for(let round=0;round<4;round++)await sample();
  for(const market of [sol,fourth])assert.equal((await market.readFunding()).oracle.status,2);
  const {route,withCheckpoints}=executionTestHelpers(h,setup);
  for(const marketIndex of [0,1] as const) {
    const buy=await route({trader,actor,marketIndex,side:0,makers:[setup.instances[3*marketIndex]],
      lots:[1n],minimalMarkets:true});
    await h.send('four markets open inline '+marketIndex,await withCheckpoints(buy),[actor]);
  }
  const sources=(bytes:Uint8Array,id:number)=>sdk.listedPortfolioSourceAccounts(venue,[bytes],id);
  const watched=[trader,...sol.capitals,...fourth.capitals,sol.book,fourth.book,sol.funding,fourth.funding,setup.vault];
  const image=()=>Promise.all(watched.map(h.read));
  async function buyListed(selected:Listing,foreign:Listing,lots:bigint,expectForeign:boolean) {
    const build=await listedOrderBuilder(h,setup,selected,selected.reference+5n);
    const order=await build(lots);
    const pairs=await sources((await h.read(trader))!,selected.marketId);
    assert.deepEqual(pairs,expectForeign?[{address:foreign.listing,role:AccountRole.READONLY},
      {address:foreign.funding,role:AccountRole.WRITABLE}]:[]);
    if(expectForeign) {
      const before=await image();
      await h.send('listed trade refuses missing foreign '+foreign.marketId,await withCheckpoints(order),[actor],sdk.CLEARING_ERROR__ORACLE_SOURCE);
      assert.deepEqual(await image(),before);
    }
    await h.send('listed trade four markets buy '+selected.marketId,
      await withCheckpoints({...order,accounts:[...order.accounts!,...pairs]}),[actor]);
  }
  await sample();
  await buyListed(sol,fourth,10n,false);
  await buyListed(fourth,sol,10n,true);
  await sample();
  await buyListed(sol,fourth,10n,true);
  const held=sdk.decodeListedMargin((await h.read(trader))!);
  assert.deepEqual(held.root.positions.map(position=>position.lots),[1n,1n]);
  assert.deepEqual(held.records.map(row=>[row.market,row.lots]),[[2,20n],[258,10n]]);
  for(const [i,market] of [sol,fourth].entries()) {
    const book=sdk.getListedMarketBookDecoder().decode((await h.read(market.book))!);
    const capital=await Promise.all(market.capitals.map(async key=>sdk.decodeListedMargin((await h.read(key))!)));
    const makers=capital.flatMap(margin=>margin.records);
    assert(makers.every(row=>row.market===market.marketId));
    assert.equal(makers.reduce((sum,row)=>sum+row.lots,0n),-held.records[i].lots);
    assert.equal(book.grossLots,2n*held.records[i].lots);
  }
  const recovery=settle?await fourMarketRecovery(h,setup,sol,fourth,sample,checkReflection):undefined;
  return {sol,fourth,recovery};
}
