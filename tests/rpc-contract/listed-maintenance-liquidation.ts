import assert from 'node:assert/strict';
import type {Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import type {qualifyListedExecution} from './listed-execution.js';
import type {qualifyListedFunding} from './listed-funding.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;
const scale=1_000_000_000n;

export async function qualifyListedMaintenance(h:CanonicalHarness,setup:Setup,
  market:Awaited<ReturnType<typeof qualifyListedExecution>>,
  publisher:Awaited<ReturnType<typeof qualifyListedFunding>>,capitals:Address[],small:boolean) {
  const keeper=setup.traderOwners[1],{withCheckpoints}=executionTestHelpers(h,setup);
  assert.notEqual(keeper.address,setup.traderOwner.address);
  const read=async(key:Address)=>(await h.read(key))!;
  const margin=async()=>sdk.decodeListedMargin(await read(market.trader));
  const generation=(await margin()).records[0].generation;
  const image=()=>Promise.all([market.trader,...capitals,market.book,setup.vault,setup.safety].map(read));
  const refuse=async(label:string,lots:bigint,error:number,side:0|1=1,guard=generation,minProceeds=0n)=>{
    const previous=await image();
    await h.send('listed liquidation '+label,await withCheckpoints(await market.build(lots,{actor:keeper,generation:guard,side,minProceeds})),[keeper],error);
    assert.deepEqual(await image(),previous,label);
  };
  await setup.sample();
  await publisher.sampleActive();
  await refuse('refuses healthy trader',7n,sdk.CLEARING_ERROR__LIQUIDATION);
  // A move against the ETH short consumes collateral supporting the SOL long.
  setup.sourcePrices.eth=32_100n*100_000n;
  for(let round=0;round<4;round++) { await setup.sample();await publisher.sampleActive(); }
  await refuse('rejects increasing the target SOL long',7n,sdk.CLEARING_ERROR__LIQUIDATION,0);
  await refuse('requires the current SOL generation',7n,sdk.CLEARING_ERROR__LIQUIDATION,1,generation+1n);
  // Move the three standing bids while retaining the independently sampled index.
  await publisher.refreshQuotesAndSources(154n);
  const currentWindows=()=>Promise.all([setup.marketState(0),setup.marketState(1),
    read(publisher.funding).then(bytes=>sdk.getListedFundingDecoder().decode(bytes).values)]);
  let window=await currentWindows();
  assert.deepEqual(window.map(m=>[m.fundingIndexScaled,m.oracle.premiumScaled,m.oracle.fundingBase]),
    [[0n,0n,0n],[0n,0n,0n],[0n,0n,0n]]);
  const health=(cash:bigint,solLots:bigint,solCost:bigint)=>{
    const lots=[1n,-10n,solLots],basis=[-60_002n,299_980n,solCost];
    let equity=cash,maintenance=0n;
    for(const [i,m] of window.entries()) {
      const claim=basis[i]+lots[i]*(lots[i]>0n?m.lower:m.upper);
      if(claim<0n) equity+=claim;
      maintenance+=((lots[i]<0n?-lots[i]:lots[i])*m.upper+19n)/20n;
    }
    return {equity,deficit:maintenance>equity?maintenance-equity:0n};
  };
  const before=await margin(), cash=before.root.cash;
  assert.deepEqual(before.root.positions.map(p=>[p.lots,p.virtualScaled]),[[1n,-60_002n*scale],[-10n,299_980n*scale]]);
  assert.deepEqual(before.records.map(p=>[p.market,p.lots,p.virtualScaled]),[[2,10n,-1520n*scale]]);
  const start=health(cash,10n,-1520n),fee=1n,amount=7n*152n;
  const end=health(cash-fee,3n,-1520n+amount);
  assert(start.equity>=0n && start.deficit>end.deficit && end.deficit>0n && end.equity>=start.equity);
  const vault=await read(setup.vault);
  const ix=await market.build(7n,{actor:keeper,side:1,generation});
  await h.send('listed liquidation keeper reduces seven SOL lots',await withCheckpoints(ix),[keeper]);
  const after=await margin();
  assert.deepEqual(after.root.positions,before.root.positions);
  assert.equal(after.root.cash,cash-fee);
  assert.deepEqual(after.records.map(p=>[p.market,p.lots,p.virtualScaled,p.generation]),[[2,3n,(-1520n+amount)*scale,generation]]);
  assert.deepEqual(await read(setup.vault),vault);
  const opposing=await Promise.all(capitals.map(async key=>sdk.decodeListedMargin(await read(key))));
  assert.equal(opposing.flatMap(m=>m.records).reduce((sum,p)=>sum+p.lots,0n),-3n);
  const first={start,end,gross:amount,fee,remainingLots:3n,keeper:keeper.address,trader:setup.traderOwner.address};
  if(!small) return first;
  // With ETH at 31,729 its adverse upper price is 32,047. The residual
  // whole-account shortfall is eight atoms, small enough for a one-lot cure.
  setup.sourcePrices.eth=31_729n*100_000n;
  for(let round=0;round<4;round++) { await setup.sample();await publisher.sampleActive(); }
  await publisher.refreshQuotesAndSources(154n);
  window=await currentWindows();
  assert.deepEqual(window.map(m=>[m.fundingIndexScaled,m.oracle.premiumScaled,m.oracle.fundingBase]),
    [[0n,0n,0n],[0n,0n,0n],[0n,0n,0n]]);
  const residual=-1520n+amount;
  const beforeSmall=health(after.root.cash,3n,residual),afterSmall=health(after.root.cash-1n,2n,residual+152n);
  assert.deepEqual([window[1].upper,beforeSmall.deficit,afterSmall.deficit],[32_047n,8n,0n]);
  const unchanged=await image();
  await h.send('listed liquidation ordinary small sale refuses',await withCheckpoints(await market.build(1n,undefined,1)),
    [setup.traderOwner],sdk.CLEARING_ERROR__ROUTE_HEALTH);
  assert.deepEqual(await image(),unchanged);
  await refuse('aborts the bounded two-lot search',2n,sdk.CLEARING_ERROR__ROUTE_SEARCH_LIMIT);
  // Only the first bid can deliver 303 net atoms for two lots. Any split
  // involving a 143-atom bid falls short even before the fee.
  await publisher.refreshQuotesAndSources([154n,145n,145n]);
  await refuse('refuses two lots past recovery at the qualifying bid',2n,sdk.CLEARING_ERROR__ROUTE_HEALTH,1,generation,303n);
  await h.send('listed liquidation restores maintenance with one SOL lot',
    await withCheckpoints(await market.build(1n,{actor:keeper,side:1,generation})),[keeper]);
  const cured=await margin();
  assert.equal(cured.root.cash,after.root.cash-1n);
  assert.deepEqual(cured.root.positions,after.root.positions);
  assert.deepEqual(cured.records.map(p=>[p.lots,p.virtualScaled,p.generation]),[[2n,(residual+152n)*scale,generation]]);
  assert.deepEqual(await read(setup.vault),vault);
  await refuse('preserves the last two healthy lots',1n,sdk.CLEARING_ERROR__LIQUIDATION);
  return {...first,small:{before:beforeSmall,after:afterSmall,gross:152n,fee:1n,remainingLots:2n}};
}
