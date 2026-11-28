// The same trader buys one BTC lot from each maker. Independently derive every
// cash movement from those three fills, the test deposits and the frozen price.
import assert from 'node:assert/strict';
import {getTokenDecoder} from '@solana-program/token';
import {AccountRole,type Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {prepareFundedListing} from './sealed-market-opening.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;

export async function qualifyInventoryDefault(h:CanonicalHarness,rpc:Pick<sdk.UserRpc,'call'>,setup:Setup) {
  const {traderOwner,venue,feeds}=setup, [trader]=setup.roots;
  const {route,root,withCheckpoints,guard}=executionTestHelpers(h,setup);
  const raw=async(address:Address)=>(await h.read(address))!;
  const tokens=async(address:Address)=>getTokenDecoder().decode(await raw(address)).amount;
  const sol=await prepareFundedListing(h,rpc,setup,'SOL',2,150n,1);
  await setup.qualify();
  await h.send('seal funded inventory venue',[sdk.getActivateLiquidityInstruction(setup.safetyCommon),sol.opening]);
  await setup.qualify();
  for(const [index,maker] of setup.instances.slice(0,3).entries()) {
    const instruction=await route({trader,actor:traderOwner,marketIndex:0,side:0,makers:[maker],lots:[1n],minimalMarkets:true});
    await h.send('open one BTC lot with maker '+index,await withCheckpoints(instruction),[traderOwner]);
    const margin=await root(maker.capital);
    assert.deepEqual([margin.positions[0].lots,margin.positions[0].virtualScaled],[-1n,60_002n*1_000_000_000n]);
  }
  const before=await root(trader);
  assert.deepEqual([before.cash,before.positions[0].lots],[29_991n,3n]);
  await sol.sampleActive();
  setup.sourcePrices.btc=50_000_000_000n;
  await setup.freshSources();

  const owners=[...setup.instances.map(maker=>({key:maker.capital,signer:maker.owner,token:maker.token.address})),
    ...setup.roots.map((key,index)=>({key,signer:setup.traderOwners[index],token:setup.traderTokens[index].address})),
    ...sol.capitals.map(key=>({key,signer:setup.traderOwners[1],token:setup.traderTokens[1].address}))];
  const [episode]=await sdk.deriveListedDefault(venue),[members]=await sdk.deriveMemberPage(venue,0n);
  const base={...setup.common,episode,btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1]};
  const freeze=await sdk.getFreezeListedDefaultInstructionAsync({...base,payer:setup.payer,directory:sol.directory,
    members,target:trader,primaryBtc:feeds[0].feed,primaryCollateral:feeds[1].feed,guardBtc:feeds[2].feed,
    guardCollateral:feeds[3].feed,primaryEth:feeds[4].feed,guardEth:feeds[5].feed,
    safetyEpoch:sdk.getVenueSafetyDecoder().decode(await raw(setup.safety)).epoch});
  await h.send('wider default freezes three makers',await withCheckpoints({...freeze,accounts:[...freeze.accounts!,
    ...[sol.listing,sol.funding,sol.book,sol.primaryAsset.feed,sol.guardAsset.feed].map(address=>({address,role:AccountRole.READONLY}))]}));
  const frozen=sdk.getListedDefaultDecoder().decode(await raw(episode)).snapshot;
  assert.deepEqual(frozen.markets.slice(0,3).map(m=>[m.market,m.reference,m.funding,m.insurance,m.fees]),
    [[0,50_000n,0n,9n,30n],[1,30_000n,0n,0n,0n],[2,150n,0n,0n,0n]]);
  assert.equal(frozen.memberCount,11n);
  // At the frozen index each maker is owed 10,002. The trader supplies 29,991
  // atoms, insurance 9. Baseline pays 30,000/30,006 = 5,000/5,001. At a six-
  // atom haircut, the unique minimum of sum(charge² / gain) charges each two.
  const denominator=5_001;
  const settle=async(terminalRate:number)=>{
    const ix=await sdk.getSettleListedDefaultInstructionAsync({...base,epoch:frozen.epoch,selected:64,denominator,
      numerators:[5_000,denominator,denominator,terminalRate,denominator,denominator]});
    return {...ix,accounts:[...ix.accounts!,...[sol.book,...owners.map(owner=>owner.key)].map(address=>({address,role:AccountRole.WRITABLE}))]};
  };
  const watched=[episode,venue,setup.safety,setup.vault,sol.book,...setup.ledgers,...owners.map(owner=>owner.key)];
  const snapshot=()=>Promise.all(watched.map(raw));
  const original=await snapshot();
  await h.send('wider default refuses understated insurance-backed payout',[await settle(5_000)],[],sdk.CLEARING_ERROR__RESOLUTION);
  assert.deepEqual(await snapshot(),original);
  await h.send('wider default settles three makers',[await settle(denominator)]);
  const cash=[1_010_000n,1_010_000n,1_010_000n,1_000_000n,1_000_000n,1_000_000n,0n,1_000_000n,100_000n,100_000n,100_000n];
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
  assert.equal(paid,7_330_000n);
  assert.equal(await tokens(setup.vault),30n);
  assert.equal(frozen.allocatedVault,paid+30n);
  return {selected:64,plans:2,spent:[9n,0n,0n],charged:[6n,0n,0n],cash};
}
