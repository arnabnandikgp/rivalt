/** Two flat creditors draw 50 each only after full flat insurance. */
import { recoveryBank } from "./recovery-bank.js";
import { includeRegister, shards } from "./recovery-shadow.js";
import { withRecoveryPayment } from "../../packages/sdk/src/recovery.js";
import assert from "node:assert/strict";
import {writeFileSync} from "node:fs";
import {AccountRole, type Instruction, type Address} from "@solana/kit";
import {getMintToInstruction} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import {getV03IsolatedDecoder, getV03MarketRiskEntryDecoder} from "@rivalt/sdk/v03-preparation";
import {getFeeCounterDecoder} from "@rivalt/sdk/unified";
import {marketFeeCounters} from "@rivalt/sdk/unified-execution";
import {createCounterpartyFixture} from "./v03-counterparty-rpc.js";
import {quoteUnits} from "./v03-profile.js";
import type {SettlementHarness} from "./v03-fills-rpc.js";

function word(n:bigint) {
  const b=Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
}

export async function trial(c:SettlementHarness) {
  assert.equal(shards, 8);
  const {payer,governance,protocol,owner,domain,vault,ledger,mint,read}=c;
  const f=await createCounterpartyFixture(c,8,undefined,{
    lots:2n,depth:12n,shards,collateral:80n,balances:[102n,100n,102n]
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
  const snapshots = recoveryBank(c, 8);
  await snapshots.track(() => items.map(t => t[0]), settlement, risk, fees, [A.wallet.address, C.wallet.address]);
  const reversed = process.env.RIVALT_FIRST_A === "1";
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
    const funded=0n;
    assert.equal(positions.reduce((a,p)=>a+p.cash,0n)+pending+pool/scale,384n+funded+draw);
    assert.equal(await c.token(vault),vault0+funded+draw);
    assert((await c.token(vault))>=cash.activeAtoms+cash.settlementAtoms+cash.feeAtoms);
    await snapshots.capture();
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
    await send("R05 open "+t.name,[includeRegister(await f.makeOrder(t,true,200n,201n,1n), t.shard, maker.shard)],[t.signer]);
  await f.reprice(250n);
  await check("gap",0);
  await send("R05 detect maker",[withPage(v.getRecordDefaultPendingInstruction({...source,payer,evidence,epoch:1n}))]);
  await send("R05 recovery",[withPage(v.getEnterDefaultRecoveryInstruction({
    ...source,guardian:owner,role,evidence}))],[owner]);
  await check("recovery",2);
  for (const t of [A,C])
    await send("R05 reduce "+t.name,[includeRegister(await f.makeOrder(t,false,250n,249n,1n), t.shard, maker.shard)],[t.signer]);
  await check("flat",2);
  const collect=v.getCollectLossInstruction({...source,signer:payer});
  await send("R05 collect",[includeRegister({...collect,accounts:[...collect.accounts,...[maker.position,settlement].map(
    address=>({address,role:AccountRole.WRITABLE}))]}, maker.shard)]);
  await check("collected",2);
  for (const t of [A,C]) await send("R05 blocked "+t.name,[await f.pay(t,50n)],[t.signer],6020);
  const payout = async (actor: typeof A) => withRecoveryPayment(await f.pay(actor, 50n), {
    marketId: 8, shards, shard: actor.shard, evidence, source: maker.position, journal, vault,
  });
  await send("reject early creditor", [await payout(A)], [A.signer], 6012);
  const topup=(amount:bigint)=>send("fund "+amount,[
    getMintToInstruction({mint,token:c.wallet,mintAuthority:payer,amount}),
    v.getTopUpInsuranceInstruction({funder:owner,domain,market,mint,insuranceAuthority,insuranceVault,insurance,
      source:c.wallet,amount})],[owner]);
  const draw=v.getInsureFlatDefaultInstruction({...source,insurance,insuranceAuthority,insuranceVault,
    mint,vault,vaultAuthority,settlement,journal,evidence,epoch:1n,
    generation:(await ip(maker.position)).core.generation,recordSequence:(await rec(maker.record)).sequence});
  await topup(18n);
  await send("R05 one short",[includeRegister(draw, maker.shard)],[],6037);
  await check("nineteen",2);
  await topup(1n);
  await send("R05 insure",[includeRegister(draw, maker.shard)]);
  await check("insured",2,20n);
  for (const t of reversed ? [A, C] : [C, A]) {
    assert.equal(await c.token(insuranceVault), 0n);
    const before = await ip(t.position);
    await send("pay " + t.name, [await payout(t)], [t.signer]);
    const after = await ip(t.position);
    assert.equal(after.cash - before.cash, 50n);
    assert.equal(after.core.trading + after.core.funding, 0n);
    await check("paid " + t.name, 2, 20n);
  }
  if (process.env.RIVALT_VENUE === "1") {
    for (const t of [A, C]) {
      const initial = await c.token(t.wallet.address);
      await send("withdraw " + t.name, [
        v.getMoveIsolatedCashInstruction({ owner: t.signer, margin: t.margin, position: t.position,
          amount: 50n, toPosition: false }),
        v.getWithdrawInstruction({ owner: t.signer, domain, margin: t.margin, ledger, mint, vaultAuthority,
          vault, wallet: t.wallet.address, amount: 50n }),
      ], [t.signer]);
      assert.equal(await c.token(t.wallet.address), initial + 50n);
      assert.equal((await policy()).settlementStatus, 2);
    }
  }
  await c.main.flush();
  await snapshots.finalize();
  const tx = c.main.checks.filter(t => String(t.label).includes("individual ")).map(t => ({
    label: String(t.label).split("individual ")[1], cu: t.computeUnits, keys: t.loadedAccounts,
    bytes: t.bytes, error: t.error,
  }));
  writeFileSync(c.dir + "/r05.json", c.serialized({ arm: "insurance", reversed, rows, tx }) + "\n");
}
