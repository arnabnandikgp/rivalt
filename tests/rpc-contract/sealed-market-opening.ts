import assert from 'node:assert/strict';
import {AccountRole, type Address, type Instruction} from '@solana/kit';
import {getTransferSolInstruction} from '@solana-program/system';
import {getMintToInstruction} from '@solana-program/token';
import * as sdk from '@rivalt/sdk';
import {registerFinancialTestMargin} from './account-membership-setup.js';
import {symmetricPayoutShape, type CanonicalHarness} from './canonical-maker-cases.js';
import {appendCoverage} from './coverage-provisioning.js';
import {executionTestHelpers} from './liquidity-execution-helpers.js';
import type {liquidityExecutionSetup} from './liquidity-execution-setup.js';
import {qualifyListedExecution} from './listed-execution.js';
import {initializeFixtureFeed, publishFixtureFeed} from './oracle-fixture.js';

type Setup = Awaited<ReturnType<typeof liquidityExecutionSetup>>;

export async function prepareFundedListing(h:CanonicalHarness, rpc:Pick<sdk.UserRpc,'call'>, setup:Setup,
  symbol:string,marketId:number,reference:bigint,firstSubaccount:number) {
  const {common,venue,payer,mint,primary,guard,updater}=setup;
  const [, makerOwner]=setup.traderOwners, makerToken=setup.traderTokens[1].address;
  const [portfolio]=await sdk.deriveAccountPortfolio(venue,makerOwner.address,0);

  const [listing]=await sdk.findListingPda({venue,marketId});
  const [listingIndex]=await sdk.findListingIndexPda({listing});
  const [registry]=await sdk.findLiquidityRegistryPda({market:listing});
  const [funding]=await sdk.findFundingPda({listing});
  const [configuration]=await sdk.findListedFundingPublisherPda({listing});
  const [directory]=await sdk.findDirectoryPda({venue});
  const [book]=await sdk.findBookPda({listing});
  const primaryAsset=await sdk.listingOracle(symbol,primary.address);
  const guardAsset=await sdk.listingOracle(symbol,guard.address);
  await h.send(`prepare ${symbol} price feeds`,[
    initializeFixtureFeed(primaryAsset.feed,primary.address,primaryAsset.feedId),
    initializeFixtureFeed(guardAsset.feed,guard.address,guardAsset.feedId)],[primary,guard]);
  await h.send(`register ${symbol} in custody`,[await sdk.getRegisterMarketListingInstructionAsync({
    ...common,authority:payer,marketId,symbol:sdk.listingSymbol(symbol),lotsPerUnit:1_000_000n,
    oraclePublisher:primary.address,oracleFeed:primaryAsset.feed})]);
  await h.send(`bind ${symbol} and collateral sources`,[await sdk.getBindListingIndexInstructionAsync({
    ...common,authority:payer,listing,listingIndex,market:setup.markets[0],primaryCollateral:setup.feeds[1].feed,
    guardCollateral:setup.feeds[3].feed})]);
  const registrations=(await sdk.registeredMakerPdas(listing,3)).map(([key])=>key);
  const capitals:Address[]=[];
  const reprice:((sequence:bigint,anchor:bigint)=>Instruction)[]=[];
  const regions=symmetricPayoutShape.asks.map((region,index)=>index===0?{...region,endLots:22_000n}:region);
  const shape={...symmetricPayoutShape,longCap:22_000n,shortCap:22_000n,asks:regions,bids:regions};
  await h.send('mint collateral for the three dedicated makers',[
    getMintToInstruction({mint:mint.address,token:makerToken,mintAuthority:payer,amount:300_000n})]);
  for (const [instance,registration] of registrations.entries()) {
    const subaccountIndex=instance+firstSubaccount, maker=setup.instances[instance];
    const [capital]=await sdk.deriveMarginAccount(portfolio,subaccountIndex);
    capitals.push(capital);
    await registerFinancialTestMargin(h,common,payer,{owner:makerOwner,portfolio,margin:capital,subaccountIndex,
      mode:1,isolatedMarketIndex:sdk.LISTED_CAPITAL_TAG,role:1});
    const [config]=await maker.module.findCurveConfigPda({capital});
    const [price]=await maker.module.findCurvePricePda({config});
    const [capitalBinding]=await sdk.deriveCapitalBinding(capital);
    const deposit=await sdk.getDepositAccountInstructionAsync({...common,owner:makerOwner,margin:capital,
      quoteMint:mint.address,userToken:makerToken,amount:100_000n});
    const curve=await maker.module.getInitializeListedCurveInstructionAsync({...maker.makerCommon,
      venue,owner:makerOwner,listing,capital,config,price,instance,shape,updater:updater.address,expiry:1_000_000n});
    await h.send(`fund ${symbol} maker `+instance,[deposit,curve],[makerOwner]);
    await h.send(`admit ${symbol} maker `+instance,[await sdk.getAdmitListedMakerInstructionAsync({...common,
      authority:payer,owner:makerOwner,listing,capital,capitalBinding,registration,instance,config,price,
      pricingProgram:maker.pricingProgram,programData:maker.controlCommon.programData})],[makerOwner]);
    reprice.push((sequence,anchor)=>maker.module.getRepriceInstruction({...maker.makerCommon,config,price,actor:updater,
      expectedControl:1n,expectedSequence:sequence,anchor}));
  }
  const seal=await sdk.getSealListedLiquidityInstructionAsync({...common,authority:payer,listing,registry});
  await h.send(`seal ${symbol} maker directory`,[{...seal,accounts:[...seal.accounts,
    ...registrations.map(address=>({address,role:AccountRole.READONLY}))]}]);
  await h.send(`initialize the ${symbol} funding publisher`,[await sdk.getInitializeListedFundingInstructionAsync({
    ...common,authority:payer,listing,registry,listingIndex,funding,configuration,publisher:updater.address})]);
  const readFunding=async()=>sdk.getListedFundingDecoder().decode((await h.read(funding))!).values;
  let priceSequence=0n;
  async function sampleActive() {
    const state=await readFunding();
    const publisher=sdk.getFundingPublisherDecoder().decode((await h.read(configuration))!);
    await setup.waitUntil((state.oracle.sampledAt>publisher.lastObservedTime?state.oracle.sampledAt:publisher.lastObservedTime)+2n);
    const now=await setup.now();
    await h.send(`publish ${symbol} index inputs`,[
      publishFixtureFeed(primaryAsset.feed,primary.address,now,{price:reference*1_000_000n,confidence:100_000n}),
      publishFixtureFeed(guardAsset.feed,guard.address,now,{price:reference*1_000_000n,confidence:100_000n}),
      publishFixtureFeed(setup.feeds[1].feed,primary.address,now,{price:1_000_000n,confidence:1_000n}),
      publishFixtureFeed(setup.feeds[3].feed,guard.address,now,{price:1_000_000n,confidence:1_000n}),
      ...reprice.map(build=>build(priceSequence,reference))],[primary,guard,updater]);
    priceSequence++;
    const input=await sdk.readListedFundingReport(rpc,venue,marketId);
    assert.equal(input.report.outcome,0,input.coverageReason??`${symbol} depth`);
    await h.send(`publish ${symbol} funding report`,[await sdk.getPublishListedFundingInstructionAsync({
      ...common,...input.instructionAccounts,publisher:updater,report:input.report})],[updater]);
    return readFunding();
  }
  await sampleActive();
  const opening=await sdk.getOpenFundedListedVenueInstructionAsync({...common,authority:payer,listing,
    registry,membership:common.registry,directory,book,funding});
  return {listing,listingIndex,marketId,directory,book,registry,registrations,capitals,funding,primaryAsset,guardAsset,
    opening,readFunding,sampleActive,reference,async repriceAt(anchor:bigint) {
      await h.send('reprice '+symbol+' makers',reprice.map(build=>build(priceSequence,anchor)),[updater]);
      priceSequence++;
    }};
}

export async function qualifySealedOpening(h:CanonicalHarness, rpc:Pick<sdk.UserRpc,'call'>,
  setup:Setup, members:Map<Address,Address>, scenario:'sealed-opening'|'late-opening'|'sealed-portfolio') {
  const {venue,payer}=setup, [trader]=setup.traderOwners;
  const {listing,book,directory,registry,registrations,capitals,funding,opening,readFunding,sampleActive}=
    await prepareFundedListing(h,rpc,setup,'SOL',2,150n,1);
  await setup.qualify();
  const activation=sdk.getActivateLiquidityInstruction(setup.safetyCommon);
  const image=()=>Promise.all([venue,setup.safety,...setup.markets,listing,book,directory,funding,setup.vault,
    ...setup.roots,...capitals].map(h.read));
  if (scenario==='late-opening') {
    await h.send('open the BTC/ETH venue',[activation]);
    await setup.qualify();
    const {route,withCheckpoints}=executionTestHelpers(h,setup);
    const [margin]=setup.roots, maker=setup.instances[0];
    const buy=await route({trader:margin,actor:trader,marketIndex:0,side:0,makers:[maker],lots:[1n],minimalMarkets:true});
    await h.send('open one BTC lot',await withCheckpoints(appendCoverage(buy,[members.get(margin)!,members.get(maker.capital)!])),[trader]);
    const before=await image();
    await h.send('refuse late SOL admission',[opening],[],sdk.CLEARING_ERROR__PROFILE);
    assert.deepEqual(await image(),before);
    assert.equal(sdk.getMarginAccountDecoder().decode((await h.read(margin))!).positions[0].lots,1n);
    assert.equal(await h.read(directory),null);
    return;
  }
  const before=await image();
  const intervening=getTransferSolInstruction({source:payer,destination:trader.address,amount:1n});
  await h.send('refuse a gap between activation and sealing',[activation,intervening,opening],[],sdk.CLEARING_ERROR__PROFILE);
  assert.deepEqual(await image(),before);
  assert.equal(await h.read(directory),null);
  const portfolioCase=scenario==='sealed-portfolio';
  const {route,withCheckpoints}=executionTestHelpers(h,setup);
  const [margin]=setup.roots;
  const inlineOrder=(marketIndex:0|1)=>route({trader:margin,actor:trader,marketIndex,side:marketIndex,
    makers:[setup.instances[3*marketIndex]],lots:[marketIndex===0?1n:10n],minimalMarkets:true});
  await qualifyListedExecution(h,setup,listing,{registrations,capitals,registry},{sampleActive,funding},false,
    {checkMembership:true,solOnly:!portfolioCase,qualify:async checked=>{
      await h.send('seal funded market set at activation',[activation,checked]);
      if(portfolioCase) {
        await setup.qualify();
        await h.send('sealed portfolio opens BTC',await withCheckpoints(await inlineOrder(0)),[trader]);
        await h.send('sealed portfolio opens ETH',await withCheckpoints(await inlineOrder(1)),[trader]);
      }
    }});
  if(portfolioCase) {
    await setup.sample();
    await sampleActive();
    const before=await image(), prior=sdk.decodeListedMargin((await h.read(margin))!);
    await h.send('sealed portfolio refuses unchecked SOL exposure',await withCheckpoints(await inlineOrder(0)),
      [trader],sdk.CLEARING_ERROR__ORACLE_SOURCE);
    assert.deepEqual(await image(),before);
    const sources=await sdk.listedPortfolioSourceAccounts(venue,[(await h.read(margin))!]);
    assert.deepEqual(sources,[{address:listing,role:AccountRole.READONLY},{address:funding,role:AccountRole.WRITABLE}]);
    const buy=await inlineOrder(0);
    await h.send('sealed portfolio buys BTC while holding SOL',await withCheckpoints({
      ...buy,accounts:[...buy.accounts!,...sources]}),[trader]);
    const after=sdk.decodeListedMargin((await h.read(margin))!);
    assert.deepEqual(after.root.positions.map(position=>position.lots),[2n,-10n]);
    assert.equal(after.root.nonce,prior.root.nonce+1n);
    assert.deepEqual(after.records.map(row=>[row.market,row.lots,row.entry]),prior.records.map(row=>[row.market,row.lots,row.entry]));
    const index=(await readFunding()).fundingIndexScaled;
    const [held]=prior.records;
    assert.equal(after.records[0].virtualScaled,held.virtualScaled-held.lots*(index-held.fundingCheckpointScaled));
    assert.equal(after.records[0].fundingCheckpointScaled,index);
    const scale=1_000_000_000n;
    const cost=prior.root.positions[0].virtualScaled-after.root.positions[0].virtualScaled;
    assert.equal(cost%scale,0n);
    const gross=cost/scale;
    assert(gross>0n);
    assert.equal(after.root.cash,prior.root.cash-(gross*2n+9999n)/10_000n);
  }
}
