/** Two winners, a distressed maker, an actual insurance transfer and the full 24-record bound. */
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {writeFileSync} from "node:fs";
import {AccountRole, type Instruction, type Address} from "@solana/kit";
import {getMintToInstruction} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import {getV03IsolatedDecoder, getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";
import {getFeeCounterDecoder} from "@rivalt/sdk/unified";
import {marketFeeCounters} from "@rivalt/sdk/unified-execution";
import {createCounterpartyFixture} from "./v03-counterparty-rpc.js";
import {fundReceiver} from "./v03-takeover-fixture.js";
import {quoteUnits} from "./v03-profile.js";
import type {SettlementHarness} from "./v03-fills-rpc.js";

function word(n:bigint) {
  const b=Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
}

export async function trial(c:SettlementHarness) {
  assert.equal(process.env.R05_ARM,"candidate");
  const {payer,governance,protocol,owner,domain,vault,ledger,mint,read}=c;
  const f=await createCounterpartyFixture(c,8,undefined,{
    lots:2n,depth:12n,shards:1,collateral:80n,balances:[102n,100n,102n]
  });
  const {A,B,C,maker,send,settlement}=f;
  const mid=c.num(8),scale=quoteUnits.perAtom;
  const {market,marketState,risk,layout}=f.input(A);
  const role=await c.k("role",c.zero,mid,Uint8Array.of(2),c.e(owner.address));
  const insurance=await c.k("ins",mid),insuranceVault=await c.k("ins_vault",mid,c.e(mint));
  const insuranceAuthority=await c.k("ins_auth",mid),vaultAuthority=await c.k("vault_auth",c.zero,c.zero);
  const evidence=await c.k("default_case",c.e(domain),mid,word(1n));
  const journal=await c.k("ins_journal",c.e(domain),mid,c.zero);
  const source={domain,market,marketState,risk,layout,margin:maker.margin,position:maker.position,
    record:maker.record,ledger};
  const policy=async()=>getV03MarketRiskEntryDecoder(7).decode(await read(risk));
  const ip=async(k:Address)=>getV03IsolatedDecoder(7).decode(await read(k));
  const rec=async(k:Address)=>v.getExecutionRecordDecoder().decode(await read(k));
  const items=[A,B,C,maker].map(t=>[t.position,t.record]);
  const fees=await marketFeeCounters(market);
  const rows:object[]=[];
  const vault0=await c.token(vault);
  const withPage=(ix:Instruction)=>({...ix,accounts:[...ix.accounts!,{
    address:f.keys[3],role:AccountRole.READONLY}]});
  async function check(label:string, status:number, draw=0n) {
    const pol=await policy();
    const positions=await Promise.all(items.map(t=>ip(t[0])));
    const lots=positions.map(p=>p.core.q);
    const claims=positions.map(({core:p})=>p.q*250n*scale-p.basis+p.trading+p.funding+p.checkpoint);
    const pending=(await Promise.all(fees.map(async k=>
      getFeeCounterDecoder().decode(await read(k)).pendingAtoms))).reduce((a,b)=>a+b,0n);
    const pool=v.getSettlementShardDecoder().decode(await read(settlement)).poolSubatoms;
    const ins=v.getMarketInsuranceDecoder().decode(await read(insurance)).funded;
    const cash=await f.cl();
    const history=v.getInsuranceJournalDecoder().decode(await read(journal));
    assert.equal(pol.settlementStatus,status);
    assert.equal(history.grossDrawn,draw);
    assert.equal(history.writtenOffUnits,draw*scale);
    assert.equal(await c.token(insuranceVault),ins);
    assert.equal(lots.reduce((a,b)=>a+b,0n),0n);
    assert.equal(claims.reduce((a,b)=>a+b,0n),pool);
    const funded=items.length>=5?120n:0n;
    assert.equal(positions.reduce((a,p)=>a+p.cash,0n)+pending+pool/scale,384n+funded+draw);
    assert.equal(await c.token(vault),vault0+funded+draw);
    assert((await c.token(vault))>=cash.activeAtoms+cash.settlementAtoms+cash.feeAtoms);
    rows.push({label,status,revision:pol.riskPolicyVersion,epoch:pol.defaultEpoch,prepared:items.length,
      lots:lots.slice(0,5),claims:claims.slice(0,5).map(x=>x/scale),
      cash:positions.slice(0,5).map(p=>p.cash),pending,pool:pool/scale,ins,draw});
  }
  await send("guardian and insurance terms",[
    v.getGrantRoleInstruction({governance,protocol,domain,market,role,tag:2,key:owner.address,expiry:4000000000n}),
    v.getInitializeInsuranceJournalInstruction({governance,protocol,domain,market,insurance,journal,limit:500n})
  ],[governance]);
  await f.reprice(200n);
  for (const t of [A,C])
    await send("R05 open "+t.name,[await f.makeOrder(t,true,200n,201n,1n)],[t.signer]);
  await f.reprice(250n);
  await check("gap",0);
  await send("R05 detect maker",[withPage(v.getRecordDefaultPendingInstruction({...source,payer,evidence,epoch:1n}))]);
  await send("R05 recovery",[withPage(v.getEnterDefaultRecoveryInstruction({
    ...source,guardian:owner,role,evidence}))],[owner]);
  await check("recovery",2);
  for (const t of [A,C])
    await send("R05 reduce "+t.name,[await f.makeOrder(t,false,250n,249n,1n)],[t.signer]);
  await check("flat",2);
  const collect=v.getCollectLossInstruction({...source,signer:payer});
  await send("R05 collect",[{...collect,accounts:[...collect.accounts,...[maker.position,settlement].map(
    address=>({address,role:AccountRole.WRITABLE}))]}]);
  await check("collected",2);
  for (const t of [A,C]) await send("R05 blocked "+t.name,[await f.pay(t,50n)],[t.signer],6020);
  const topup=(amount:bigint)=>send("fund "+amount,[
    getMintToInstruction({mint,token:c.wallet,mintAuthority:payer,amount}),
    v.getTopUpInsuranceInstruction({funder:owner,domain,market,mint,insuranceAuthority,insuranceVault,insurance,
      source:c.wallet,amount})],[owner]);
  const draw=v.getInsureFlatDefaultInstruction({...source,insurance,insuranceAuthority,insuranceVault,
    mint,vault,vaultAuthority,settlement,journal,evidence,epoch:1n,
    generation:(await ip(maker.position)).core.generation,recordSequence:(await rec(maker.record)).sequence});
  await topup(18n);
  await send("R05 one short",[draw],[],6037);
  await check("nineteen",2);
  await topup(1n);
  await send("R05 insure",[draw]);
  await check("insured",2,20n);
  const r=await fundReceiver(c,f,76,owner,c.wallet,1n,120n);
  await send("prepare replenished receiver",[v.getPreparePositionRecordInstruction({
    payer,layout,margin:r.receiver,position:r.receiverPosition,record:r.receiverRecord})]);
  items.push([r.receiverPosition,r.receiverRecord]);
  const resolve=():Instruction=>({
    programAddress:v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    data:Buffer.concat([createHash("sha256").update("global:reconcile_isolated").digest().subarray(0,8),
      word(1n),word(3n)]),
    accounts:[domain,market,marketState,risk,layout,evidence,ledger,vault,settlement,insurance,
      insuranceVault,journal,r.capacity,...items.flat()].map(address=>({
        address,role:address===risk?AccountRole.WRITABLE:AccountRole.READONLY}))
  });
  await send("R05 no buffer",[resolve()],[],6013);
  await topup(1n);
  for(let i=0;i<19;i++){
    const id=330+i,margin=await c.root(payer.address,id);
    const position=await c.k("iso",c.e(margin),mid,c.zero);
    const record=await c.rec(position);
    await send("register empty record "+i,[
      v.getCreateMarginInstruction({owner:payer,domain,margin,id,mode:0}),
      v.getCreateIsolatedPositionInstruction({owner:payer,margin,market,position,subId:0}),
      v.getPreparePositionRecordInstruction({payer,layout,margin,position,record})]);
    items.push([position,record]);
  }
  await check("restored",2,20n);
  await send("R05 full roster",[resolve()]);
  await check("reopened",0,20n);
  for (const t of [C,A]) {
    await send("R05 pay "+t.name,[await f.pay(t,50n)],[t.signer]);
    await check("paid "+t.name,0,20n);
  }
  await c.main.flush();
  const tx=c.main.checks.filter(x=>x.label.includes("R05")).map((x:any)=>{
    assert(x.bytes<=4096 && x.loadedAccounts<=64 && x.computeUnits<=1400000 && x.version===1);
    assert.deepEqual(x.error,x.signatureWsError);
    return {label:x.label.split("individual ")[1],error:x.error,cu:x.computeUnits,bytes:x.bytes,
      keys:x.loadedAccounts,writable:x.writable,lamports:x.feeLamports};
  });
  writeFileSync(c.dir+"/r05.json",c.serialized({arm:"rescue",rows,tx})+"\n");
}
