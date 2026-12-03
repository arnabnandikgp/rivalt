import {createHash} from 'node:crypto';
import * as v03 from '@rivalt/sdk/v03';
import {it,expect} from 'vitest';
import {Keypair} from '@solana/web3.js';
import {blockhash,type Instruction} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import {json} from '../../indexer/src/events.js';
import {assertLiquidityInputWire} from './liquidity-inputs.js';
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
