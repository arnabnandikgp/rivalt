import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {getTokenDecoder} from '@solana-program/token';
import {AccountRole,type Address,type Instruction} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {CanonicalHarness} from './canonical-maker-cases.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import {eventPayloads} from '../../packages/indexer/src/events.js';
import {publishFixtureFeed} from './oracle-fixture.js';

type Setup=Awaited<ReturnType<typeof liquidityExecutionSetup>>;
export function verifyFundedSettlementReceipt(signature:string, transaction:unknown, authority:string,
  expected:{selected:number; plans:number; spent:bigint[]; charged:bigint[]; cash:bigint[]}) {
  const events=eventPayloads(signature,transaction,authority).filter(({payload})=>
    payload.subarray(0,8).equals(Buffer.from(sdk.LISTED_DEFAULT_SETTLED_EVENT_DISCRIMINATOR)));
  assert.equal(events.length,1);
  const event=sdk.getListedDefaultSettledEventDecoder().decode(events[0].payload);
  assert.deepEqual([event.selected,event.checkedPlans,event.spent,event.charged,event.finalCash],
    [expected.selected,expected.plans,expected.spent,expected.charged,expected.cash]);
}

export async function qualifyFundedListedDefault(h:CanonicalHarness, setup:Setup, market:{
  listing:Address; funding:Address; book:Address; directory:Address; capitals:Address[]; recipient:Address; extra?:{margin:Address;deposit:bigint}[];
}, scenario: 'insured' | 'residual' | 'fractional-clipping' | 'fractional-reduction' | 'wide-grid' | 'full-charge' | 'protected-partial' | 'matched-lots', fundingIndex: bigint, checkFrozen?: () => Promise<void>) {
  const {venue,payer,feeds}=setup, {guard,root,withCheckpoints}=executionTestHelpers(h,setup);
  const extra=market.extra??[];
  const extraCash=extra.reduce((sum,row)=>sum+row.deposit,0n);
  const owners=[...setup.instances.map(maker=>({margin:maker.capital,owner:maker.owner,token:maker.token})),
    ...setup.roots.map((margin,i)=>({margin,owner:setup.traderOwners[i],token:setup.traderTokens[i]})),
    {margin:market.recipient,owner:setup.traderOwner,token:setup.traderToken},
    ...market.capitals.map(margin=>({margin,owner:setup.traderOwners[1],token:setup.traderTokens[1]})),
    ...extra.map(({margin})=>({margin,owner:setup.traderOwner,token:setup.traderToken}))];
  const read=async(key:Address)=>(await h.read(key))!;
  const tokens=async(key:Address)=>getTokenDecoder().decode(await read(key)).amount;
  const safety=async()=>sdk.getVenueSafetyDecoder().decode(await read(setup.safety));
  const [episode]=await sdk.deriveListedDefault(venue);
  const [members]=await sdk.deriveMemberPage(venue,0n);
  const registered=await Promise.all(owners.map(({margin})=>root(margin)));
  assert.deepEqual(registered.map(r=>r.id),Array.from({length:12+extra.length},(_,i)=>BigInt(i)));
  const sol=sdk.getListedFundingDecoder().decode(await read(market.funding)).values.oracle.sources;
  const base={...setup.common,btc:setup.markets[0],eth:setup.markets[1],btcLedger:setup.ledgers[0],ethLedger:setup.ledgers[1],episode};
  const partial=scenario==='protected-partial', target=partial?setup.instances[0].capital:setup.roots[0];
  const freeze=await sdk.getFreezeListedDefaultInstructionAsync({...base,payer,directory:market.directory,members,target,
    primaryBtc:feeds[0].feed,primaryCollateral:feeds[1].feed,guardBtc:feeds[2].feed,guardCollateral:feeds[3].feed,
    primaryEth:feeds[4].feed,guardEth:feeds[5].feed,safetyEpoch:(await safety()).epoch});
  const withExtra=(ix:Instruction,keys:Address[],role:AccountRole):Instruction=>({...ix,accounts:[
    ...(ix.accounts??[]),...keys.map(address=>({address,role}))]});
  const freezeIx=withExtra(freeze,[market.listing,market.funding,market.book,sol[0],sol[2]],AccountRole.READONLY);
  const watched=[...owners.map(o=>o.margin),setup.vault,setup.safety,setup.venue,...setup.markets,...setup.ledgers,market.book,episode];
  const image=()=>Promise.all(watched.map(key=>h.read(key)));
  async function refuse(label:string,instructions:Instruction[],code:number,signers:typeof setup.traderOwners=[]) {
    const before=await image();
    await h.send(label,instructions,signers,code);
    assert.deepEqual(await image(),before,label);
  }
  async function prices(btc:bigint,eth:bigint,solPrice:bigint) {
    setup.sourcePrices.btc=btc;
    setup.sourcePrices.eth=eth;
    const now=await setup.now();
    const writes=await setup.sourceInstructions();
    writes.push(publishFixtureFeed(sol[0],setup.primary.address,now,{price:solPrice}),
      publishFixtureFeed(sol[2],setup.guard.address,now,{price:solPrice}));
    await h.send('publish independent default scenario prices',writes,[setup.primary,setup.guard]);
  }
  await prices(60_000_000_000n,3_000_000_000n,150_000_000n);
  await refuse('wider default refuses solvent trader',await withCheckpoints(freezeIx),sdk.CLEARING_ERROR__RESOLUTION);
  const wide = scenario === 'wide-grid';
  const matched = scenario === 'matched-lots';
  const fullCharge = scenario === 'full-charge' || matched;
  const smallShock = scenario === 'insured' || scenario === 'fractional-clipping' || wide;
  const solIndex = partial ? 152n : matched ? 328n : fullCharge ? 331n : smallShock ? 334n : 332n;
  const btcIndex = partial ? 70_506n : wide ? 52_992n : 53_002n;
  const ethIndex = partial ? 35_064n : 33_498n;
  await prices(btcIndex * 1_000_000n,ethIndex * 100_000n,solIndex * 1_000_000n);
  await refuse('wider default refuses missing listing',await withCheckpoints(freeze),sdk.CLEARING_ERROR__RESOLUTION);
  const signed:[string,Instruction][]=[];
  await h.send('wider default freezes funded venue',await withCheckpoints(freezeIx));
  signed.push(['wider default freezes funded venue',freezeIx]);
  const header=sdk.getListedDefaultDecoder().decode(await read(episode)).snapshot;
  const frozen=header.markets.slice(0,header.width);
  assert.deepEqual(frozen.map(m=>[m.market,m.reference,m.funding,m.grossLots,m.settlement,m.insurance,m.fees]),
    [[0,btcIndex,0n,matched?4n:2n,0n,partial?9n:matched?6n:3n,partial?28n:matched?20n:10n],[1,ethIndex,0n,20n,0n,15n,45n],[2,solIndex,fundingIndex,20n,0n,0n,1n]]);
  assert.deepEqual([header.target,header.memberCount,header.allocatedVault,(await safety()).mode],
    [target,BigInt(12+extra.length),(partial?6_352_719n:7_340_248n)+extraCash,2]);
  await checkFrozen?.();
  const withdraw=async(account:typeof owners[number],amount:bigint)=>sdk.getWithdrawFundedAccountInstruction({
    ...setup.common,btc:undefined,eth:undefined,btcLedger:undefined,ethLedger:undefined,owner:account.owner,margin:account.margin,userToken:account.token.address,quoteMint:setup.mint.address,
    guard:await guard(account.margin),amount});
  await refuse('wider default blocks frozen owner withdrawal',[await withdraw(owners[7],1n)],sdk.CLEARING_ERROR__PROFILE,[owners[7].owner]);
  // Independent historical fills: [signed lots, gross entry notional]. The
  // Python reference enumerates every candidate and computes its exact rates.
  const positions=owners.map(()=>[[0,0],[0,0],[0,0]]);
  positions[0][0]=[-1,60002];positions[3][1]=[10,299980];
  positions[6]=[[1,60002],[-10,299980],[10,1520]];positions[9][2]=[-10,1520];
  if(matched) { positions[0][0]=[-2,120004]; positions[7][0]=[1,60002]; }
  const scale=1_000_000_000n;
  const claims=positions.map(row=>row.map(([lots,gross],m)=>
    BigInt(lots)*(frozen[m].reference*scale-frozen[m].funding)-BigInt(Math.sign(lots)*gross)*scale));
  if(partial) {
    // The separate trader bought at 58,002 and closed at 59,998 against maker zero.
    claims[7][0] += 1996n * scale;
    claims[0][0] -= 1996n * scale;
  }
  const inventory=positions.map((row,i)=>row.map(([lots],m)=>[lots,Number(claims[i][m]>0n?claims[i][m]/scale:0n)]));
  if(matched) inventory[0][0].push(7000); // Every short lot entered at 60,002 and freezes at 53,002.
  const proof=JSON.parse(execFileSync('python3',['tests/financial/indexed_default_certificate.py'],
    {encoding:'utf8',input:JSON.stringify({rows:registered.map(r=>[Number(r.cash),[0,0,0]]),
      scaledClaims:claims.map(row=>row.map(String)),positions:inventory,fees:frozen.map(m=>Number(m.fees+m.insurance)),
      framed:true,fullChargeWitness:fullCharge,partialChargeWitness:partial})}));
  const fractional=fundingIndex!==0n;
  if(wide) {
    // Original BTC/ETH debt weights are 701:3500. Four or five seconds of
    // signed funding give the SOL claim a denominator of 100M or 50M.
    const solDenominator = new Map([[833333n,100_000_000n],[1041666n,50_000_000n]]).get(fundingIndex);
    assert(solDenominator, 'Wide workload needs a four- or five-second signed funding window');
    assert.deepEqual(proof.numerators.slice(0,2),[0,0]);
    assert.equal(BigInt(proof.numerators[2])+(BigInt(proof.numerators[3])<<32n),4201n*solDenominator);
  }
  assert.deepEqual([proof.selected,proof.totalPlans,proof.spent,proof.charges],partial
    ? [1,21,[9,0,0],[7,0,0]] : matched ? [1,246,[6,15,0],[5,40,0]] : fullCharge
    ? [1,64,[3,15,0],[3,15,0]] : wide
    ? [0,1,[2,14,0],[0,0,0]] : smallShock
    ? [0,1,[1,5,0],[0,0,0]] : fractional ? [15,16,[3,15,0],[1,7,0]] : [13,14,[3,15,0],[1,6,0]]);
  // Funding leaves a sub-atom liability on the SOL maker. The final whole-atom
  // payouts leave one more atom with it and one fewer with the ETH creditor.
  const adjustment=fractional?1n:0n;
  const expected:bigint[]=proof.cash.map(BigInt);
  if(partial) {
    assert.deepEqual([proof.protectedPlans,proof.enumeratedSelected,proof.checkedPlans],[8,7,2]);
    assert.deepEqual(proof.numerators,[625,624,625,625,0,7,961,960,961,961]);
    assert.deepEqual(expected,[0n,1000000n,1000000n,1050660n,1000000n,1000000n,0n,1001970n,0n,100000n,100000n,100000n]);
  } else if(matched) {
    assert.deepEqual([proof.protectedPlans,proof.checkedPlans],[246,2]);
    assert.deepEqual(proof.numerators,[42000,41985,41952,42000,3,3,3,3]);
    assert.deepEqual(expected,[1013995n,1000000n,1000000n,1034960n,1000000n,1000000n,0n,992987n,0n,98240n,100000n,100000n]);
  } else if(fullCharge) {
    // The debtor collects 1,790 SOL-market atoms. Its 41,964 available atoms
    // split 1:5 against debts of 7,000 and 35,000. Insurance pays 3 and 15.
    assert.deepEqual([proof.baselineLoss,proof.enumeratedSelected,proof.protectedPlans,proof.checkedPlans],
      [['3','15','0'],63,64,2]);
    assert.deepEqual(proof.numerators,[21000,20991,20991,21000,3,3,3,3]);
    assert.deepEqual(expected,[1006997n,1000000n,1000000n,1034985n,1000000n,1000000n,0n,1000000n,0n,98210n,100000n,100000n]);
  } else assert.deepEqual(expected,[
    wide?1007009n:smallShock?1007000n:1006999n,1000000n,1000000n,wide?1035000n:(smallShock?1035000n:1034993n)-adjustment,
    1000000n,1000000n,0n,1000000n,0n,(smallShock?98180n:98200n)+adjustment,100000n,100000n,...extra.map(row=>row.deposit),
  ]);
  const settle=async(selected:number,numerators:number[],accounts=owners.map(o=>o.margin))=>withExtra(
    await sdk.getSettleListedDefaultInstructionAsync({...base,epoch:header.epoch,selected,denominator:proof.denominator,numerators}),
    [market.book,...accounts],AccountRole.WRITABLE);
  await refuse('wider default refuses missing creditor',[await settle(proof.selected,proof.numerators,owners.slice(1).map(o=>o.margin))],
    sdk.CLEARING_ERROR__RESOLUTION);
  await refuse('wider default refuses incorrect selection',[await settle(proof.selected===0 ? 1 : 0,proof.numerators)],sdk.CLEARING_ERROR__RESOLUTION);
  const rates=proof.numerators.slice();
  rates[wide?4:fractional?2:1]--;
  await refuse('wider default refuses incorrect rate',[await settle(proof.selected,rates)],sdk.CLEARING_ERROR__RESOLUTION);
  const settleIx=await settle(proof.selected,proof.numerators);
  await h.send('wider default settles complete funded venue',[settleIx]);
  signed.push(['wider default settles complete funded venue',settleIx]);
  assert.equal((await safety()).mode,3);
  assert(sdk.getListedDefaultDecoder().decode(await read(episode)).completed);
  assert.deepEqual(await Promise.all(owners.map(async({margin})=>(await root(margin)).cash)),expected);
  await refuse('wider default refuses settlement replay',[settleIx],sdk.CLEARING_ERROR__RESOLUTION);
  for(const [i,account] of owners.entries()) {
    const amount=expected[i];
    if(amount===0n)continue;
    const wallet=await tokens(account.token.address),vault=await tokens(setup.vault);
    await h.send('wider owner withdraws settled cash '+i,[await withdraw(account,amount)],[account.owner]);
    assert.equal(await tokens(account.token.address),wallet+amount);
    assert.equal(await tokens(setup.vault),vault-amount);
    assert.equal((await root(account.margin)).cash,0n);
  }
  const retained=partial ? 89n : matched ? 66n : wide ? 58n : smallShock ? 68n : 56n;
  assert.equal(await tokens(setup.vault),retained);
  return {signed,episode,expected,search:{enumerated:proof.totalPlans,protected:proof.protectedPlans,
    bestEnumerated:proof.enumeratedSelected,checked:proof.checkedPlans,selected:proof.selected,proofWords:proof.numerators.length},
    allocation:{selected:proof.selected,plans:proof.checkedPlans,spent:proof.spent.map(BigInt),
    charged:proof.charges.map(BigInt),cash:expected},withdrawals:expected.filter(amount=>amount>0n).length,retained};
}
