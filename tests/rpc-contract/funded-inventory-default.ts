// Independently derive cash movements from signed one-lot BTC fills, owner
// deposits and the frozen indices. The linked book also has a two-lot ETH short.
import assert from 'node:assert/strict';
import {getTokenDecoder} from '@solana-program/token';
import {AccountRole,type Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {prepareFundedListing} from './sealed-market-opening.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;

export async function qualifyInventoryDefault(h:CanonicalHarness,rpc:Pick<sdk.UserRpc,'call'>,setup:Setup,linked=false) {
  const {traderOwner,venue,feeds}=setup, [trader]=setup.roots;
  const {route,root,withCheckpoints,guard}=executionTestHelpers(h,setup);
  const raw=async(address:Address)=>(await h.read(address))!;
  const tokens=async(address:Address)=>getTokenDecoder().decode(await raw(address)).amount;
  const sol=await prepareFundedListing(h,rpc,setup,'SOL',2,150n,1);
  await setup.qualify();
  await h.send('seal funded inventory venue',[sdk.getActivateLiquidityInstruction(setup.safetyCommon),sol.opening]);
  await setup.qualify();
  for(let index=0;index<3;index++) {
    const maker=setup.instances[linked?0:index];
    const buyer=linked?setup.roots[index]:trader, actor=linked?setup.traderOwners[index]:traderOwner;
    const instruction=await route({trader:buyer,actor,marketIndex:0,side:0,makers:[maker],lots:[1n],minimalMarkets:true});
    await h.send('inventory BTC match '+index,await withCheckpoints(instruction),[actor]);
    const margin=await root(maker.capital), shorts=BigInt(linked?index+1:1);
    assert.deepEqual([margin.positions[0].lots,margin.positions[0].virtualScaled],[-shorts,shorts*60_002n*1_000_000_000n]);
  }
  if(linked) {
    const sell=await route({trader,actor:traderOwner,marketIndex:1,side:1,makers:[setup.instances[3]],lots:[2n],minimalMarkets:true});
    await h.send('inventory cross trader shorts two ETH lots',await withCheckpoints(sell),[traderOwner]);
    const position=(await root(trader)).positions[1];
    assert.deepEqual([position.lots,position.virtualScaled],[-2n,59_996n*1_000_000_000n]);
  }
  const before=await root(trader);
  assert.deepEqual([before.cash,before.positions[0].lots],linked?[30_005n,1n]:[29_991n,3n]);
  await sol.sampleActive();
  const btcIndex=linked?393_341n:50_000n, ethIndex=linked?60_000n:30_000n;
  setup.sourcePrices.btc=btcIndex*1_000_000n;
  setup.sourcePrices.eth=ethIndex*100_000n;
  await setup.freshSources();

  const owners=[...setup.instances.map(maker=>({key:maker.capital,signer:maker.owner,token:maker.token.address})),
    ...setup.roots.map((key,index)=>({key,signer:setup.traderOwners[index],token:setup.traderTokens[index].address})),
    ...sol.capitals.map(key=>({key,signer:setup.traderOwners[1],token:setup.traderTokens[1].address}))];
  const [episode]=await sdk.deriveListedDefault(venue),[members]=await sdk.deriveMemberPage(venue,0n);
  const base={...setup.common,episode,btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1]};
  const freeze=await sdk.getFreezeListedDefaultInstructionAsync({...base,payer:setup.payer,directory:sol.directory,
    members,target:linked?setup.instances[0].capital:trader,primaryBtc:feeds[0].feed,primaryCollateral:feeds[1].feed,guardBtc:feeds[2].feed,
    guardCollateral:feeds[3].feed,primaryEth:feeds[4].feed,guardEth:feeds[5].feed,
    safetyEpoch:sdk.getVenueSafetyDecoder().decode(await raw(setup.safety)).epoch});
  await h.send('wider default freezes three makers',await withCheckpoints({...freeze,accounts:[...freeze.accounts!,
    ...[sol.listing,sol.funding,sol.book,sol.primaryAsset.feed,sol.guardAsset.feed].map(address=>({address,role:AccountRole.READONLY}))]}));
  const frozen=sdk.getListedDefaultDecoder().decode(await raw(episode)).snapshot;
  assert.deepEqual(frozen.markets.slice(0,3).map(m=>[m.market,m.reference,m.funding,m.insurance,m.fees]),
    [[0,btcIndex,0n,9n,30n],[1,ethIndex,0n,linked?3n:0n,linked?9n:0n],[2,150n,0n,0n,0n]]);
  assert.equal(frozen.memberCount,BigInt(owners.length));
  // At the frozen index each maker is owed 10,002. The trader supplies 29,991
  // atoms, insurance 9. Baseline pays 30,000/30,006 = 5,000/5,001. At a six-
  // atom haircut, the unique minimum of sum(charge² / gain) charges each two.
  // In the linked book all three traders are owed 333,339 by the same BTC
  // maker. The maker and insurance can fund 333,337 per trader. Trader zero
  // can therefore pay all 60,004 of its ETH debt, including 29,999 backed by BTC.
  const denominator=linked?333_339:5_001, baselineRate=linked?333_337:5_000;
  const settle=async(terminalRate:number)=>{
    const ix=await sdk.getSettleListedDefaultInstructionAsync({...base,epoch:frozen.epoch,selected:64,denominator,
      numerators:[baselineRate,denominator,denominator,terminalRate,denominator,denominator]});
    return {...ix,accounts:[...ix.accounts!,...[sol.book,...owners.map(owner=>owner.key)].map(address=>({address,role:AccountRole.WRITABLE}))]};
  };
  const watched=[episode,venue,setup.safety,setup.vault,sol.book,...setup.ledgers,...owners.map(owner=>owner.key)];
  const snapshot=()=>Promise.all(watched.map(raw));
  const original=await snapshot();
  await h.send('wider default refuses understated insurance-backed payout',[await settle(baselineRate)],[],sdk.CLEARING_ERROR__RESOLUTION);
  assert.deepEqual(await snapshot(),original);
  await h.send('wider default settles three makers',[await settle(denominator)]);
  const cash=linked?[0n,1_000_002n,1_000_002n,1_060_006n,1_000_002n,1_000_002n,303_338n,1_333_324n,1_333_324n,100_000n,100_000n,100_000n]:[1_010_000n,1_010_000n,1_010_000n,1_000_000n,1_000_000n,1_000_000n,0n,1_000_000n,100_000n,100_000n,100_000n];
  assert.deepEqual(await Promise.all(owners.map(async owner=>(await root(owner.key)).cash)),cash);
  let paid=0n;
  for(const [index,owner] of owners.entries()) {
    if(!cash[index])continue;
    const prior=await tokens(owner.token);
    const withdrawal=sdk.getWithdrawFundedAccountInstruction({...setup.common,btc:undefined,eth:undefined,
      btcLedger:undefined,ethLedger:undefined,owner:owner.signer,margin:owner.key,userToken:owner.token,quoteMint:setup.mint.address,
      guard:await guard(owner.key),amount:cash[index]});
    await h.send('inventory default owner exit '+index,[withdrawal],[owner.signer]);
    assert.equal(await tokens(owner.token),prior+cash[index]);
    assert.equal((await root(owner.key)).cash,0n);
    paid+=cash[index];
  }
  const retained=linked?42n:30n;
  assert.equal(paid,linked?8_330_000n:7_330_000n);
  assert.equal(await tokens(setup.vault),retained);
  assert.equal(frozen.allocatedVault,paid+retained);
  return {selected:64,plans:2,spent:[9n,0n,0n],charged:[6n,0n,0n],cash};
}
