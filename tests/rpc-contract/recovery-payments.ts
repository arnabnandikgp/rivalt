import { includeRegister, shards } from "./recovery-shadow.js";
import { recoveryBank } from "./recovery-bank.js";
/** Adapted from the R05 control. The owner can collect while new risk remains paused. */
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {writeFileSync} from "node:fs";
import {AccountRole, type Address, type Instruction} from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import {getV03IsolatedDecoder, getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";
import {marketFeeCounters} from "@rivalt/sdk/unified-execution";
import {getFeeCounterDecoder} from "@rivalt/sdk/unified";
import {createCounterpartyFixture} from "./v03-counterparty-rpc.js";
import {withRecoveryPayment} from "../../packages/sdk/src/recovery.js";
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
  assert.equal(clearingSchema, 7);
  const id=8, scale=quoteUnits.perAtom, mid=c.num(id);
  const {payer,owner,governance,protocol,read,ledger,mint,vault,domain}=c;
  const f=await createCounterpartyFixture(c,id,undefined,{
    lots:1n,depth:12n,shards,collateral:1500n,balances:[101n,111n,111n]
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
  const snapshots = recoveryBank(c, id);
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
    await snapshots.capture();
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
  await send("R05 equal pair",[extra(includeRegister(pair,A.shard,B.shard),[f.keys[0],f.keys[1]],AccountRole.WRITABLE)]);
  assert.equal(v.getAdlAuthorizationDecoder().decode(await read(authorization)).used,1);
  await check("pair closed",1,880n);
  assert.equal((await ip(B.position)).core.trading,100n*scale);
  await send("R05 pending payment",[await f.pay(B,100n)],[B.signer],6020);
  const pay = async (amount: bigint) => withRecoveryPayment(await f.pay(B, amount), {
    marketId: id, shards, shard: B.shard, evidence, source: A.position, journal, vault,
  });
  const payout = await pay(100n);
  await send("withhold incomplete proof", [{ ...payout, accounts: payout.accounts!.slice(0, -1) }], [B.signer], 6027);
  await send("revert second request", [await pay(40n), payout], [B.signer], 6012);
  await check("rollback", 1, 880n);
  await send("pay forty", [await pay(40n)], [B.signer]);
  await check("partial", 1, 880n);
  const vaultAuthority = await c.k("vault_auth", c.zero, c.zero);
  await send("cash out while paused", [
    await pay(60n),
    v.getMoveIsolatedCashInstruction({ owner: B.signer, margin: B.margin, position: B.position,
      amount: 100n, toPosition: false }),
    v.getWithdrawInstruction({ owner: B.signer, domain, margin: B.margin, ledger, mint, vaultAuthority,
      vault, wallet: B.wallet.address, amount: 100n }),
  ], [B.signer]);
  assert.equal(await c.token(B.wallet.address), wallet0 + 100n);
  await check("withdrawn", 1, 880n);
  await send("refuse repeated payout", [payout], [B.signer], 6012);
  const riskOrder = await f.makeOrder(C, true, 880n, 881n, 1n);
  await send("risk stays paused", [includeRegister(riskOrder, C.shard, maker.shard)], [C.signer], 6020);
  assert.equal((await policy()).settlementStatus, 1);
  await c.main.flush();
  await snapshots.finalize();
  const tx = c.main.checks.filter(t => String(t.label).includes("individual ")).map(t => ({
    label: String(t.label).split("individual ")[1], cu: t.computeUnits, keys: t.loadedAccounts,
    bytes: t.bytes, error: t.error,
  }));
  writeFileSync(c.dir + "/r05.json", c.serialized({ arm: "payments", rows, tx }) + "\n");
}
