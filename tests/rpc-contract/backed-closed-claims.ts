import assert from 'node:assert/strict';
import {getTokenDecoder} from '@solana-program/token';
import {AccountRole,address,type Address,type Instruction} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import {appendCoverage} from './coverage-provisioning.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;
const scale=1_000_000_000n;

export async function prepareClosedClaims(h:CanonicalHarness,setup:Setup,lanes:Map<Address,Address>) {
  const {route,root,guard,withCheckpoints}=executionTestHelpers(h,setup);
  const trader=setup.roots[1],actor=setup.traderOwners[1];
  const withdraw=sdk.getWithdrawFundedAccountInstruction({...setup.common,owner:actor,margin:trader,
    userToken:setup.traderTokens[1].address,quoteMint:setup.mint.address,guard:await guard(trader),
    amount:(await root(trader)).cash-16_000n});
  await h.send('flat book trader sets aside 16000 funded atoms',await withCheckpoints(appendCoverage(withdraw,[lanes.get(trader)!])),[actor]);
  for(const [market,side,reference] of [[0,0,60_000n],[1,0,30_000n],[1,1,55_000n],[0,1,40_000n]] as const) {
    if(market===0) setup.sourcePrices.btc=reference*1_000_000n;
    else setup.sourcePrices.eth=reference*100_000n;
    await setup.qualify();
    const maker=setup.instances[market*3],state=await root(trader);
    const ix=await route({trader,actor,marketIndex:market,side,makers:[maker],lots:[1n],minimalMarkets:true,
      reduceOnly:side===1,generation:side===1?state.positions[market].generation:undefined});
    await h.send('flat book '+(side?'close ':'open ')+(market?'ETH':'BTC'),await withCheckpoints(
      appendCoverage(ix,[lanes.get(trader)!,lanes.get(maker.capital)!])),[actor]);
  }
  const target=await root(trader);
  assert.deepEqual(target.positions.map(p=>[p.lots,p.virtualScaled]),[[0n,-20_004n*scale],[0n,24_996n*scale]]);
  assert.equal(target.cash,16_000n-13n-7n-11n-8n);
  setup.sourcePrices.btc=60_000_000_000n;setup.sourcePrices.eth=3_000_000_000n;
  await setup.qualify();
}

export async function settleClosedClaims(h:CanonicalHarness,setup:Setup,directory:Address,book:Address,listing:Address,
  funding:Address,capitals:Address[],cashRecipient:Address) {
  const {root,guard,withCheckpoints}=executionTestHelpers(h,setup);
  const safety=async()=>sdk.getVenueSafetyDecoder().decode((await h.read(setup.safety))!);
  const target=setup.roots[1],btc=setup.instances[0],eth=setup.instances[3];
  const [episode]=await sdk.deriveListedDefault(setup.venue), [members]=await sdk.deriveMemberPage(setup.venue,0n);
  const sources=sdk.getListedFundingDecoder().decode((await h.read(funding))!).values.oracle.sources,feeds=setup.feeds;
  const freeze=await sdk.getFreezeListedDefaultInstructionAsync({...setup.common,payer:setup.payer,directory,
    btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1],
    members,episode,target,primaryBtc:feeds[0].feed,primaryCollateral:feeds[1].feed,guardBtc:feeds[2].feed,guardCollateral:feeds[3].feed,
    primaryEth:feeds[4].feed,guardEth:feeds[5].feed,safetyEpoch:(await safety()).epoch});
  const ro=(address:Address)=>({address,role:AccountRole.READONLY});
  const rw=(address:Address)=>({address,role:AccountRole.WRITABLE});
  const owners=[...setup.instances.map(m=>m.capital),...setup.roots,cashRecipient,...capitals];
  const beforeSafety=await h.read(setup.safety);
  const freezeAccounts=[...freeze.accounts!,...[listing,funding,book,sources[0],sources[2]].map(ro)];
  await h.send('backed claims refuse standalone venue freeze',await withCheckpoints({...freeze,accounts:freezeAccounts}),[],sdk.CLEARING_ERROR__RESOLUTION);
  const terminal=await sdk.getSettleListedDefaultInstructionAsync({...setup.common,episode,
    btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1],
    epoch:(await safety()).resolutionEpoch+1n,selected:0,denominator:1,numerators:[1,1,1]});
  const prefixed=await withCheckpoints({...freeze,accounts:[...freezeAccounts,ro(address('Sysvar1nstructions1111111111111111111111111'))]});
  await h.send('backed claims roll back paired terminal settlement',[...prefixed,
    {...terminal,accounts:[...terminal.accounts!,...[book,...owners].map(rw)]}],[],sdk.CLEARING_ERROR__RESOLUTION);
  assert.deepEqual(await h.read(setup.safety),beforeSafety);
  assert.equal(await h.read(episode),null);
  const affected=[btc.capital,eth.capital,target];
  const unaffected=[book,setup.safety,setup.vault,...owners.filter(key=>!affected.includes(key))];
  const image=(keys:Address[])=>Promise.all(keys.map(h.read));
  const before=await image(unaffected),balances=await Promise.all(affected.map(root));
  const ix=await sdk.getSettleBackedClosedClaimsInstructionAsync({...setup.common,directory,targetId:(await root(target)).id,safetyEpoch:(await safety()).epoch});
  const pay:Instruction={...ix,accounts:[...ix.accounts!,...setup.ledgers.map(rw),ro(book),...owners.map(key=>affected.includes(key)?rw(key):ro(key))]};
  await h.send('backed claims require complete cohort',await withCheckpoints({...pay,accounts:pay.accounts!.slice(0,-1)}),[],sdk.CLEARING_ERROR__RESOLUTION);
  await h.send('backed claims pay closed BTC from funded ETH',await withCheckpoints(pay));
  const after=await Promise.all(affected.map(root));
  assert.deepEqual(after.map(r=>r.cash),[balances[0].cash+20_004n,balances[1].cash-24_996n,balances[2].cash+4_992n]);
  assert(after.every(r=>r.positions.every(p=>p.virtualScaled===0n && p.lots===0n)));
  assert.deepEqual(await image(unaffected),before);
  await h.send('backed claims reject a second payment',await withCheckpoints(pay),[],sdk.CLEARING_ERROR__RESOLUTION);
  const tokens=async(key:Address)=>getTokenDecoder().decode((await h.read(key))!).amount;
  const wallet=await tokens(btc.token.address),vault=await tokens(setup.vault);
  const exit=sdk.getWithdrawFundedAccountInstruction({...setup.common,btc:undefined,eth:undefined,btcLedger:undefined,ethLedger:undefined,
    margin:btc.capital,owner:btc.owner,userToken:btc.token.address,quoteMint:setup.mint.address,amount:20_004n,guard:await guard(btc.capital)});
  await h.send('backed claims creditor withdraws BTC gain',await withCheckpoints(exit),[btc.owner]);
  assert.equal(await tokens(btc.token.address),wallet+20_004n);assert.equal(await tokens(setup.vault),vault-20_004n);
  return {paid:20_004n,after:after.map(r=>r.cash),unaffected:unaffected.length,openSolLots:10n};
}
