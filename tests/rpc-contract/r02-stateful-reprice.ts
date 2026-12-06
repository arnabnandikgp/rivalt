import assert from "node:assert/strict";
import { mkdirSync,writeFileSync } from "node:fs";
import type {Address} from "@solana/kit";
import {openCanonicalRpcHarness} from "./canonical-rpc-harness.js";
import {menuInstruction} from "./r02-stateful.js";
import type {SettlementHarness} from "./v03-fills-rpc.js";
import type {RiskPage} from "@rivalt/sdk/v03-preparation";
import {getV03MarginDecoder} from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import {clearingSchema} from "./v03-profile.js";

export async function race(x:SettlementHarness,margin:Address,record:Address,pages:RiskPage[]){
  const maker=x.makers[2], url=process.env.RIVALT_RPC_URL!, ws=process.env.RIVALT_WS_URL!;
  const dir=x.dir+"/research-drift";mkdirSync(dir);
  const writerDir=dir+"/writer";mkdirSync(writerDir);
  const writer=await openCanonicalRpcHarness(url,ws,writerDir,{deferFinality:true});
  const publish=async (anchor:bigint)=>{
    const p=m.getPriceDecoder().decode(await x.read(maker.price));
    await writer.h.send("maker reprice "+anchor,[x.publish(maker,p.sequence,anchor)],[maker.signer]);
  };
  const reader=await openCanonicalRpcHarness(url,ws,dir,{deferFinality:true,heapSize:()=>262144,computeUnitLimit:()=>1400000,
    beforeBroadcast:async label=>{if(label==="signed before live repricing")await publish(95n);}});
  try {
    const intent=await x.order(true,1n,110n,undefined,true,pages);
    const ix=menuInstruction(intent,109n,[0n,0n,0n],[[1,0,0],[0,1,0],[0,0,1]]);
    const before=getV03MarginDecoder(clearingSchema).decode(await x.read(margin));
    const used=v.getMakerLaneDecoder().decode(await x.read(maker.lane)).consumedAsk;
    await reader.h.send("signed before live repricing",[ix],[x.owner]);
    const after=getV03MarginDecoder(clearingSchema).decode(await x.read(margin));
    assert.equal(after.cash,before.cash-1n);
    assert.equal(v.getMakerLaneDecoder().decode(await x.read(maker.lane)).consumedAsk,used+1n);
    const newIx=menuInstruction(await x.order(true,1n,110n,undefined,true,pages),109n,[0n,0n,0n],[[1,0,0],[0,1,0],[0,0,1]]);
    await Promise.all([reader.h.send("concurrent price and fill",[newIx],[x.owner]),publish(96n)]);
    assert.equal(v.getMakerLaneDecoder().decode(await x.read(maker.lane)).consumedAsk,used+2n);
    await reader.flush();await writer.flush();
    writeFileSync(dir+"/results.json",x.serialized({read:reader.checks,write:writer.checks,record,price:maker.price}));
  } finally {reader.ws.close();writer.ws.close();}
}
