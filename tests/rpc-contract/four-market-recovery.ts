import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {getTokenDecoder} from '@solana-program/token';
import {AccountRole,type Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import type {prepareFundedListing} from './sealed-market-opening.js';
import {listedOrderBuilder} from './listed-execution.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import {publishFixtureFeed} from './oracle-fixture.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;
type Listing=Awaited<ReturnType<typeof prepareFundedListing>>;
const scale=1_000_000_000n;

export async function fourMarketRecovery(h:CanonicalHarness,setup:Setup,sol:Listing,fourth:Listing,sample:()=>Promise<void>,checkReflection=false) {
  const {venue,traderOwner,feeds}=setup,[trader]=setup.roots;
  const {withCheckpoints,guard,root}=executionTestHelpers(h,setup);
  const raw=async(key:Address)=>(await h.read(key))!;
  const balance=async(key:Address)=>getTokenDecoder().decode(await raw(key)).amount;
  const financial={...setup.common,btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1]};
  const listed=[sol,fourth];
  const portfolio=async()=>sdk.decodeListedMargin(await raw(trader));
  const cash=(await root(trader)).cash;
  const sources=await sdk.listedPortfolioSourceAccounts(venue,[await raw(trader)]);
  const withdraw=sdk.getWithdrawFundedAccountInstruction({...financial,btcLedger:undefined,ethLedger:undefined,owner:traderOwner,margin:trader,userToken:setup.traderToken.address,
    quoteMint:setup.mint.address,guard:await guard(trader),amount:cash-11_000n});
  const wallet=await balance(setup.traderToken.address),vault=await balance(setup.vault);
  await h.send('listed cash four markets owner withdrawal',await withCheckpoints({...withdraw,accounts:[...withdraw.accounts!,...sources]}),[traderOwner]);
  assert.equal(await balance(setup.traderToken.address),wallet+cash-11_000n);
  assert.equal(await balance(setup.vault),vault-(cash-11_000n));
  setup.sourcePrices.btc=53_000_000_000n;
  for(let round=0;round<4;round++)await sample();
  const windows=[await setup.marketState(0),await setup.marketState(1),await sol.readFunding(),await fourth.readFunding()];
  assert(windows.every(m=>m.oracle.status===2 && m.oracle.premiumScaled===0n && m.fundingIndexScaled===0n));
  const debt=(margin:Awaited<ReturnType<typeof portfolio>>)=>{
    const positions=[...margin.root.positions,...margin.records];
    let equity=margin.root.cash,maintenance=0n;
    for(const [i,p] of positions.entries()) {
      const price=p.lots>=0n?windows[i].lower:windows[i].upper;
      const claim=p.virtualScaled+p.lots*price*scale;
      if(claim<0n)equity-=(-claim+scale-1n)/scale;
      const lots=p.lots>=0n?p.lots:-p.lots;
      maintenance+=(lots*windows[i].upper+19n)/20n;
    }
    return {equity,deficit:maintenance>equity?maintenance-equity:0n};
  };
  const before=await portfolio(),start=debt(before);
  assert(start.equity>=0n && start.deficit>0n,'the cross trader must breach maintenance with positive equity');
  const keeper=setup.traderOwners[1];
  // Stand a bid inside the independent liquidation band. A maker quote alone
  // cannot move the oracle bounds or the published funding sample.
  await sol.repriceAt(154n);
  const order=await (await listedOrderBuilder(h,setup,sol,155n))(5n,{actor:keeper,
    generation:before.records[0].generation,side:1});
  const foreign=await sdk.listedPortfolioSourceAccounts(venue,[await raw(trader)],sol.marketId);
  await h.send('listed liquidation four markets keeper reduces SOL',await withCheckpoints({
    ...order,accounts:[...order.accounts!,...foreign]}),[keeper]);
  const reduced=await portfolio(),after=debt(reduced);
  assert(after.deficit<start.deficit && after.equity>=0n);
  assert.deepEqual(reduced.records.map(p=>[p.market,p.lots]),[[2,15n],[258,10n]]);
  assert.deepEqual(reduced.root.positions.map(p=>p.lots),[1n,1n]);
  assert.equal(reduced.root.cash,10_999n);

  const owners=[...setup.instances.map(m=>({key:m.capital,signer:m.owner,token:m.token.address})),
    ...setup.roots.map((key,i)=>({key,signer:setup.traderOwners[i],token:setup.traderTokens[i].address})),
    ...listed.flatMap(m=>m.capitals.map(key=>({key,signer:setup.traderOwners[1],token:setup.traderTokens[1].address})))];
  const roots=await Promise.all(owners.map(o=>root(o.key)));
  assert.deepEqual(roots.map(r=>r.id),Array.from({length:14},(_,i)=>BigInt(i)));
  const allPositions=await Promise.all(owners.map(async ({key},i)=>{
    const r=roots[i],bytes=await raw(key);
    const extras=bytes.length>sdk.INLINE_MARGIN_BYTES?sdk.decodeListedMargin(bytes).records:[];
    return [...r.positions,...listed.map(m=>extras.find(p=>p.market===m.marketId)??{
      lots:0n,virtualScaled:0n,fundingCheckpointScaled:0n})];
  }));
  const debtor=allPositions.findIndex(row=>row[3].lots===-10n);
  assert(debtor>=0 && roots[debtor].cash===100_000n);
  const fourthIndex=10_253n;
  setup.sourcePrices.btc=60_000_000_000n;
  const now=await setup.now();
  const ticks=await setup.sourceInstructions();
  for(const [i,m] of listed.entries())for(const [feed,publisher] of [[m.primaryAsset,setup.primary],[m.guardAsset,setup.guard]] as const) {
    ticks.push(publishFixtureFeed(feed.feed,publisher.address,now,{price:(i===1?fourthIndex:150n)*1_000_000n}));
  }
  await h.send('publish four-market default prices',ticks,[setup.primary,setup.guard]);
  const [episode]=await sdk.deriveListedDefault(venue),[members]=await sdk.deriveMemberPage(venue,0n);
  const base={...financial,episode};
  const freeze=await sdk.getFreezeListedDefaultInstructionAsync({...base,payer:setup.payer,directory:sol.directory,members,
    target:owners[debtor].key,primaryBtc:feeds[0].feed,primaryCollateral:feeds[1].feed,guardBtc:feeds[2].feed,
    guardCollateral:feeds[3].feed,primaryEth:feeds[4].feed,guardEth:feeds[5].feed,
    safetyEpoch:sdk.getVenueSafetyDecoder().decode(await raw(setup.safety)).epoch});
  await h.send('wider default freezes four markets',await withCheckpoints({...freeze,accounts:[...freeze.accounts!,
    ...listed.flatMap(m=>[m.listing,m.funding,m.book,m.primaryAsset.feed,m.guardAsset.feed].map(address=>({address,role:AccountRole.READONLY})))]}));
  const snapshot=sdk.getListedDefaultDecoder().decode(await raw(episode)).snapshot, frozen=snapshot.markets.slice(0,snapshot.width);
  assert.deepEqual(frozen.map(m=>[m.market,m.reference,m.funding]),[[0,60_000n,0n],[1,30_000n,0n],[2,150n,0n],[258,fourthIndex,0n]]);
  const claims=allPositions.map(row=>row.map((p,i)=>p.virtualScaled+p.lots*(frozen[i].reference*scale-frozen[i].funding+p.fundingCheckpointScaled)));
  assert.equal(claims[debtor][3],-100_010n*scale);
  const inventory=allPositions.map((row,i)=>row.map((p,j)=>[Number(p.lots),Number(claims[i][j]>0n?claims[i][j]/scale:0n)]));
  const proof=JSON.parse(execFileSync('python3',['tests/financial/indexed_default_certificate.py'],{encoding:'utf8',
    input:JSON.stringify({rows:roots.map(r=>[Number(r.cash),[0,0,0,0]]),scaledClaims:claims.map(row=>row.map(String)),
      positions:inventory,fees:frozen.map(m=>Number(m.fees+m.insurance)),framed:true})}));
  const settle=await sdk.getSettleListedDefaultInstructionAsync({...base,epoch:snapshot.epoch,selected:proof.selected,
    denominator:proof.denominator,numerators:proof.numerators});
  const accounts=[...listed.map(m=>m.book),...owners.map(o=>o.key)].map(address=>({address,role:AccountRole.WRITABLE}));
  if(checkReflection) {
    const watched = [episode, setup.safety, setup.vault, ...owners.map(owner=>owner.key), sol.book, fourth.book];
    const before = await Promise.all(watched.map(raw));
    const falseMirror = await sdk.getSettleListedDefaultInstructionAsync({...base,epoch:snapshot.epoch,
      selected:proof.selected | 128,denominator:0,numerators:[2 | (258 << 16), ...roots.map((_,i)=>i), ...proof.numerators]});
    await h.send('wider default refuses unequal frozen markets in four markets',
      [{...falseMirror,accounts:[...falseMirror.accounts!,...accounts]}],[],sdk.CLEARING_ERROR__RESOLUTION);
    assert.deepEqual(await Promise.all(watched.map(raw)),before);
  }
  await h.send('wider default settles four markets',[{...settle,accounts:[...settle.accounts!,...accounts]}]);
  assert(sdk.getListedDefaultDecoder().decode(await raw(episode)).completed);
  assert.deepEqual(await Promise.all(owners.map(async o=>(await root(o.key)).cash)),proof.cash.map(BigInt));
  let paid=0n;
  for(const [i,o] of owners.entries()) {
    const amount=BigInt(proof.cash[i]);
    if(!amount)continue;
    const prior=await balance(o.token);
    await h.send('four markets owner exit '+i,[sdk.getWithdrawFundedAccountInstruction({...setup.common,btc:undefined,eth:undefined,
      btcLedger:undefined,ethLedger:undefined,owner:o.signer,margin:o.key,userToken:o.token,quoteMint:setup.mint.address,
      guard:await guard(o.key),amount})],[o.signer]);
    assert.equal(await balance(o.token),prior+amount);
    assert.equal((await root(o.key)).cash,0n);
    paid+=amount;
  }
  const retained=await balance(setup.vault);
  assert.equal(retained+paid,snapshot.allocatedVault);
  return {initialDeficit:String(start.deficit),afterReduction:String(after.deficit),
    selected:proof.selected,charges:proof.charges,spent:proof.spent,paid:String(paid),retained:String(retained)};
}
