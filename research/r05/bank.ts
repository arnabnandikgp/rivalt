/** R05. Copied beside the signed RPC fixtures in the disposable archive. */
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {writeFileSync} from "node:fs";
import {AccountRole, type Address, type Instruction} from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import {getV03IsolatedDecoder, getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";
import {marketFeeCounters} from "@rivalt/sdk/unified-execution";
import {getFeeCounterDecoder} from "@rivalt/sdk/unified";
import {createCounterpartyFixture} from "./v03-counterparty-rpc.js";
import {fundReceiver} from "./v03-takeover-fixture.js";
import {clearingSchema, quoteUnits} from "./v03-profile.js";
import type {SettlementHarness} from "./v03-fills-rpc.js";

const word = (n: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
};
const extra = (ix: Instruction, keys: Address[], role: AccountRole) =>
  ({...ix, accounts: [...ix.accounts!, ...[...new Set(keys)].map(address=>({address,role}))]});

export async function trial(c: SettlementHarness) {
  const arm = process.env.R05_ARM;
  assert(clearingSchema === 7 && (arm === "control" || arm === "candidate"));
  const id=8, scale=quoteUnits.perAtom, mid=c.num(id);
  const {payer,owner,governance,protocol,read,ledger,mint,vault,domain}=c;
  const f=await createCounterpartyFixture(c,id,undefined,{
    lots:1n,depth:12n,shards:1,collateral:1500n,balances:[101n,111n,111n]
  });
  const {A,B,C,maker,settlement,send}=f;
  const accounts=f.input(A), {market,marketState,layout,risk}=accounts;
  assert.equal(v.getMarketDecoder().decode(await read(market)).crossEligible,0);
  const role=await c.k("role",c.zero,mid,Uint8Array.of(2),c.e(owner.address));
  const journal=await c.k("ins_journal",c.e(domain),mid,c.zero);
  const insurance=await c.k("ins",mid);
  const insuranceVault=await c.k("ins_vault",mid,c.e(mint));
  const evidence=await c.k("default_case",c.e(domain),mid,word(1n));
  const authorization=await c.k("adl_auth",c.e(evidence),c.e(role),word(1n));
  const policy=async()=>getV03MarketRiskEntryDecoder(7).decode(await read(risk));
  const ip=async(k:Address)=>getV03IsolatedDecoder(7).decode(await read(k));
  const rec=async(k:Address)=>v.getExecutionRecordDecoder().decode(await read(k));
  const fees=await marketFeeCounters(market);
  const rows:object[]=[];
  const wallet0=await c.token(B.wallet.address);
  let items=[A,B,C,maker].map(t=>[t.position,t.record]);
  const custody0=await c.token(vault);
  async function check(label:string, status:number, price:bigint) {
    const pol=await policy(), cash=await f.cl();
    const pool=v.getSettlementShardDecoder().decode(await read(settlement));
    const pos=await Promise.all(items.map(t=>ip(t[0])));
    const lots=pos.map(p=>p.core.q);
    const claim=pos.map(({core:p})=>p.q*price*scale-p.basis+p.trading+p.funding+p.checkpoint);
    const pending=(await Promise.all(fees.map(async key=>
      getFeeCounterDecoder().decode(await read(key)).pendingAtoms))).reduce((a,b)=>a+b,0n);
    const returned=await c.token(B.wallet.address)-wallet0;
    assert.equal(pol.settlementStatus,status);
    assert.equal(lots.reduce((a,b)=>a+b,0n),0n);
    assert.equal(claim.reduce((a,b)=>a+b,0n),pool.poolSubatoms);
    assert.equal(pool.dustSubatoms,0n);
    assert.equal(await c.token(insuranceVault),1n);
    assert.equal(await c.token(vault),custody0+(items.length===5?120n:0n)-returned);
    assert.equal(pos.reduce((a,p)=>a+p.cash,0n)+pool.poolSubatoms/scale+pending+returned,
      1823n+(items.length===5?120n:0n));
    assert((await c.token(vault))>=cash.activeAtoms+cash.feeAtoms+cash.settlementAtoms);
    for (const [i,t] of items.entries()) assert.equal((await rec(t[1])).indexed,Number(lots[i]!==0n));
    rows.push({label,status,epoch:pol.defaultEpoch,revision:pol.riskPolicyVersion,lots,
      claims:claim.map(x=>x/scale),cash:pos.map(p=>p.cash),pending,returned,pool:pool.poolSubatoms/scale});
  }
  await send("set scoped guardian and draw budget",[
    v.getGrantRoleInstruction({governance,protocol,domain,market,role,tag:2,key:owner.address,expiry:4000000000n}),
    v.getInitializeInsuranceJournalInstruction({governance,protocol,domain,market,insurance,journal,limit:500n})
  ],[governance]);
  await f.reprice(1000n);
  await f.relay(A,B,1000n,false,1n);
  await f.refresh(880n);
  await check("gap",0,880n);
  const observe=v.getRecordDefaultPendingInstruction({...accounts,payer,position:A.position,evidence,epoch:1n});
  await send("R05 detect",[extra(observe,[f.keys[0]],AccountRole.READONLY)]);
  await check("pending",1,880n);
  assert.equal(v.getDefaultCaseDecoder().decode(await read(evidence)).deficit,20n*scale);
  const permit=v.getAuthorizeEmergencyAdlInstruction({...accounts,guardian:owner,role,
    position:A.position,evidence,authorization,nonce:1n,keeper:payer.address,expiresAt:3999999999n,
    namedBackstop:null,reportDigest:createHash("sha256").update(c.serialized({
      insuranceVault,atoms:await c.token(insuranceVault),deficit:20n,receiver:null})).digest()});
  await send("R05 authorize",[extra(permit,[f.keys[0]],AccountRole.READONLY)],[owner]);
  const pair=v.getAdlPairInstruction({...accounts,keeper:payer,writableWitnesses:[],role,evidence,authorization,
    position:A.position,opposite:B.margin,oppositePosition:B.position,oppositeRecord:B.record,
    settlement,vault,ledger,insurance,insuranceVault,journal,
    sourceSequence:(await rec(A.record)).sequence,oppositeSequence:(await rec(B.record)).sequence,
    oppositeGeneration:(await ip(B.position)).core.generation});
  await send("R05 equal pair",[extra(pair,[f.keys[0],f.keys[1]],AccountRole.WRITABLE)]);
  assert.equal(v.getAdlAuthorizationDecoder().decode(await read(authorization)).used,1);
  await check("pair closed",1,880n);
  assert.equal((await ip(B.position)).core.trading,100n*scale);
  await send("R05 pending payment",[await f.pay(B,100n)],[B.signer],6020);
  const r=await fundReceiver(c,f,76,owner,c.wallet,1n,120n);
  await send("prepare replenished receiver",[v.getPreparePositionRecordInstruction({
    payer,layout,margin:r.receiver,position:r.receiverPosition,record:r.receiverRecord})]);
  items.push([r.receiverPosition,r.receiverRecord]);
  await check("capacity restored",1,880n);
  const rev=(await policy()).riskPolicyVersion;
  const reconcile=(records:Address[][], revision=rev):Instruction=>({
    programAddress:v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    data:Buffer.concat([createHash("sha256").update("global:reconcile_isolated").digest().subarray(0,8),
      word(1n),word(revision)]),
    accounts:[domain,market,marketState,risk,layout,evidence,ledger,vault,settlement,insurance,
      insuranceVault,journal,r.capacity,...records.flat()].map(address=>({
        address,role:address===risk?AccountRole.WRITABLE:AccountRole.READONLY}))
  });
  if (arm==="control") {
    await send("R05 still held after replenishment",[await f.pay(B,100n)],[B.signer],6020);
    await check("still held",1,880n);
  } else {
    await send("R05 incomplete roster",[reconcile(items.slice(0,-1))],[],6027);
    await send("R05 outdated policy",[reconcile(items,rev-1n)],[],6034);
    const resolve=reconcile(items);
    await send("R05 interrupted bundle",[resolve,resolve],[],6034);
    await check("unchanged",1,880n);
    await send("R05 reconcile",[resolve]);
    await check("reopened",0,880n);
    assert.equal((await policy()).riskPolicyVersion,rev+1n);
    assert.equal((await policy()).defaultEpoch,1n);
    await send("R05 already reopened",[resolve],[],6034);
    await send("R05 pay",[await f.pay(B,100n)],[B.signer]);
    await check("paid",0,880n);
    const vaultAuthority=await c.k("vault_auth",c.zero,c.zero);
    await send("R05 withdraw",[
      v.getMoveIsolatedCashInstruction({owner:B.signer,margin:B.margin,position:B.position,amount:100n,toPosition:false}),
      v.getWithdrawInstruction({owner:B.signer,domain,margin:B.margin,ledger,mint,vaultAuthority,vault,
        wallet:B.wallet.address,amount:100n})],[B.signer]);
    assert.equal(await c.token(B.wallet.address),wallet0+100n);
    await check("withdrawn",0,880n);
    await f.reprice(880n);
    await f.relay(C,B,880n,false,1n);
    await check("new trade",0,880n);
    assert.equal((await ip(C.position)).core.q,1n);
    if (process.env.R05_REPEAT==="1") {
      // First, a solvent close and empty pool. The winner cannot withdraw a claim as cash.
      await f.reprice(870n);
      await f.relay(B,C,870n,false,1n);
      await check("solvent close",0,870n);
      const second=await c.k("default_case",c.e(domain),mid,word(2n));
      const source=f.input(C);
      const detect=v.getRecordDefaultPendingInstruction({...source,payer,position:C.position,
        evidence:second,epoch:2n});
      await send("R05 solvent",[detect],[],6033);
      await send("R05 pool empty",[await f.pay(B,10n)],[B.signer],6035);
      const collect=v.getCollectLossInstruction({...source,signer:payer});
      await send("R05 collect solvent",[{...collect,accounts:[...collect.accounts,...[C.position,settlement]
        .map(address=>({address,role:AccountRole.WRITABLE}))]}]);
      await send("R05 solvent payment",[await f.pay(B,10n)],[B.signer]);
      await send("R05 solvent withdraw",[
        v.getMoveIsolatedCashInstruction({owner:B.signer,margin:B.margin,position:B.position,amount:10n,toPosition:false}),
        v.getWithdrawInstruction({owner:B.signer,domain,margin:B.margin,ledger,mint,vaultAuthority,vault,
          wallet:B.wallet.address,amount:10n})],[B.signer]);
      assert.equal(await c.token(B.wallet.address),wallet0+110n);
      await check("solvent withdrawn",0,870n);
      // A new loss in the same market with the old case still on file.
      await f.reprice(880n);
      await send("R05 second entry",[await f.makeOrder(C,true,880n,881n,1n),
        await f.makeOrder(B,false,880n,879n,1n)],[C.signer,B.signer]);
      const owned=(await ip(C.position)).cash;
      assert.equal(owned,98n);
      await f.refresh(760n);
      await send("R05 second detect",[extra(detect,[f.keys[2]],AccountRole.READONLY)]);
      await check("second pending",1,760n);
      const loss=120n-owned;
      assert.equal(v.getDefaultCaseDecoder().decode(await read(second)).deficit,loss*scale);
      const auth=await c.k("adl_auth",c.e(second),c.e(role),word(1n));
      const nextPermit=v.getAuthorizeEmergencyAdlInstruction({...source,guardian:owner,role,
        position:C.position,evidence:second,authorization:auth,nonce:1n,keeper:payer.address,
        expiresAt:3999999999n,namedBackstop:null,reportDigest:createHash("sha256").update(c.serialized({
          insuranceVault,atoms:await c.token(insuranceVault),deficit:loss,capacity:r.capacity})).digest()});
      await send("R05 second authorize",[extra(nextPermit,[f.keys[2]],AccountRole.READONLY)],[owner]);
      const close=v.getAdlPairInstruction({...source,keeper:payer,writableWitnesses:[],role,
        evidence:second,authorization:auth,position:C.position,opposite:B.margin,oppositePosition:B.position,
        oppositeRecord:B.record,settlement,vault,ledger,insurance,insuranceVault,journal,
        sourceSequence:(await rec(C.record)).sequence,oppositeSequence:(await rec(B.record)).sequence,
        oppositeGeneration:(await ip(B.position)).core.generation});
      await send("R05 second pair",[extra(close,[f.keys[2],f.keys[1]],AccountRole.WRITABLE)]);
      await check("second closed",1,760n);
      await send("R05 prior epoch",[resolve],[],6034);
      const next={...resolve,accounts:resolve.accounts!.map(a=>a.address===evidence?{...a,address:second}:a),
        data:Buffer.concat([Buffer.from(resolve.data!).subarray(0,8),word(2n),word((await policy()).riskPolicyVersion)])};
      await send("R05 second reconcile",[next]);
      await check("second reopened",0,760n);
      await send("R05 second payment",[await f.pay(B,owned)],[B.signer]);
      await check("second paid",0,760n);
    }
  }
  await c.main.flush();
  const tx=c.main.checks.filter(row=>row.label.includes("R05")||row.label.includes("relay ")).map((x:any)=>{
    assert(x.bytes<=4096 && x.loadedAccounts<=64 && x.computeUnits<=1400000 && x.version===1);
    assert.deepEqual(x.error,x.signatureWsError);
    return {label:x.label.split("individual ")[1],error:x.error,cu:x.computeUnits,bytes:x.bytes,
      keys:x.loadedAccounts,writable:x.writable,lamports:x.feeLamports};
  });
  writeFileSync(c.dir+"/r05.json",c.serialized({arm:process.env.R05_REPEAT==="1"?"repeat":arm,rows,tx})+"\n");
}
