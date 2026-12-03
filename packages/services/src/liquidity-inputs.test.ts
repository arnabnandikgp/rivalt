import {createHash} from 'node:crypto';
import * as v03 from '@rivalt/sdk/v03';
import {it,expect} from 'vitest';
import {Keypair} from '@solana/web3.js';
import {blockhash,type Instruction} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import {json} from '../../indexer/src/events.js';
import {assertLiquidityInputWire} from './liquidity-inputs.js';

it('binds retained input/calculation to the original signed report across JSONB key order',async()=>{
  const payer=await Keypair.fromSeed(new Uint8Array(32).fill(44));
  const report:sdk.FundingReport={version:1,domain:new Uint8Array(32).fill(1),market:payer.address,authorityEpoch:2n,sequence:4n,
    expectedObservationSequence:6n,expectedConfigEpoch:1n,expectedTermsEpoch:1n,observedSlot:100n,observedTime:20n,
    validUntilSlot:150n,validUntilTime:26n,referencePrice:60000n,quantity:100n,bid:5999800n,ask:6000300n,outcome:0,inputDigest:new Uint8Array(32).fill(9)};
  const data=sdk.getPublishFundingReportInstructionDataEncoder().encode({report});
  async function sign(instructions:Instruction[]){
    const {transaction}=await sdk.signCanonicalInstructions({getLatestBlockhash:async()=>({blockhash:blockhash('11111111111111111111111111111111'),lastValidBlockHeight:200n})},
      payer,instructions,{computeUnitLimit:200000,loadedAccountsDataSizeLimit:8388608});
    return Buffer.from(transaction.serialize()).toString('base64');
  }
  const wire=await sign([{programAddress:sdk.CLEARING_PROGRAM_ADDRESS,accounts:[],data}]),calculation={kind:'funding-report-v1',report};
  expect(()=>assertLiquidityInputWire(wire,sdk.hex(report.inputDigest),calculation)).not.toThrow();
  const [venue,safety,market,configuration,primaryAsset,primaryCollateral,guardAsset,guardCollateral,eventAuthority,first,second,third]=
    await Promise.all(Array.from({length:12},(_,i)=>Keypair.fromSeed(new Uint8Array(32).fill(i+1)).then(key=>key.address)));
  const common={venue,safety,market,eventAuthority,program:sdk.CLEARING_PROGRAM_ADDRESS};
  const laneReport={...report,market},laneCalculation={...calculation,report:laneReport,marginLayout:'ledger-lanes'};
  const publication=sdk.withFundingCheckpoints(sdk.getPublishFundingReportInstruction({...common,configuration,publisher:payer,
    primaryAsset,primaryCollateral,guardAsset,guardCollateral,report:laneReport}),[first,second,third]);
  const checkpoint=sdk.getCheckpointMarketInstruction({...common,first,second,third});
  const digest=sdk.hex(report.inputDigest);
  const laneWire=await sign([checkpoint,publication]);
  expect(()=>assertLiquidityInputWire(laneWire,digest,laneCalculation)).not.toThrow();
  for(const invalid of [[publication],[publication,checkpoint],[{...checkpoint,accounts:[...checkpoint.accounts.slice(0,3),
    checkpoint.accounts[4],...checkpoint.accounts.slice(4)]},publication]]){
    const refused=await sign(invalid);
    expect(()=>assertLiquidityInputWire(refused,digest,laneCalculation)).toThrow(/checkpoint/);
  }
  const stored=JSON.parse(json(calculation));stored.report=Object.fromEntries(Object.entries(stored.report).reverse());
  expect(()=>assertLiquidityInputWire(wire,sdk.hex(report.inputDigest),stored)).not.toThrow();
  for(const mutate of [(value:any)=>value.report.ask='6000301',(value:any)=>value.report.authorityEpoch='3',
    (value:any)=>value.report.inputDigest='aa'.repeat(32),(value:any)=>value.kind='untrusted']) {
    const changed=structuredClone(stored);mutate(changed);expect(()=>assertLiquidityInputWire(wire,sdk.hex(report.inputDigest),changed)).toThrow(/differs/);
  }
  expect(()=>assertLiquidityInputWire(wire,'aa'.repeat(32),stored)).toThrow(/differs/);
});

it('binds each successor premium signature to the retained market and its schema',async()=>{
  const [reporter,domain,market,marketState,role,risk,funding,accumulator] = await Promise.all(
    Array.from({length:8},(_,i)=>Keypair.fromSeed(new Uint8Array(32).fill(i+20))));
  const inputDigest='87'.repeat(32);
  for(const version of [2,6]) {
    const manifest=JSON.stringify(['rivalt/v03/impact/'+version,inputDigest,[],202n.toString(),204n.toString()]);
    const ix=v03.getSamplePremiumInstruction({reporter,domain,market,marketState,role,risk,funding,accumulator,
      epoch:1n,sequence:0n,observedSlot:42n,observedTime:20n,oracleSequence:1n,oracleSource:risk,
      universeRevision:1n,impactAtoms:120n,lots:2n,bidDepth:2n,askDepth:2n,bidGross:202n,askGross:204n,
      routeDigest:createHash('sha256').update(manifest).digest()});
    const signed=await sdk.signCanonicalInstructions({getLatestBlockhash:async()=>({blockhash:blockhash('11111111111111111111111111111111'),lastValidBlockHeight:200n})},
      reporter,[ix],{computeUnitLimit:80000,loadedAccountsDataSizeLimit:4194304});
    const wire=Buffer.from(signed.transaction.serialize()).toString('base64');
    const inputs=(schema:number,listed=market.address):sdk.LiquidityAccountMap=>{
      const raw=v03.getMarketFundingEncoder().encode({version:schema,bump:0,market:listed,compressed:true,impactAtoms:120n,
        hourlyCapBps:100,maxDeviationBps:2500,universeRevision:1,makers:[3],boundaryPrice:0,boundaryPublished:0,
        boundaryAccepted:0,boundarySource:risk,boundarySequence:0,latestAccepted:0,latestAcceptedSlot:0});
      return new Map([[funding.address,{owner:v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,executable:false,data:[Buffer.from(raw).toString('base64'),'base64']}]]);
    };
    const verify=(bytes:sdk.LiquidityAccountMap)=>assertLiquidityInputWire(wire,inputDigest,{kind:'v03-funding-report',manifest},bytes);
    expect(()=>verify(inputs(version))).not.toThrow();
    expect(()=>verify(inputs(version===2?6:2))).toThrow(/bind/);
    expect(()=>verify(inputs(version,domain.address))).toThrow(/market/);
    expect(()=>verify(new Map())).toThrow(/configuration/);
  }
});
