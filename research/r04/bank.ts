// Copied next to the pinned RPC fixtures by prepare.py. Uses deterministic loopback accounts.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { isolatedPositionShard, riskPageAddress, riskDirectoryPath,
  getV03MarginDecoder, getV03IsolatedDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { traderEntitlement, individualClosure, fundReceiver, takeoverPages } from "./v03-takeover-fixture.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function trial(c: SettlementHarness) {
  const arm = process.env.R04_ARM;
  const atomic = arm==="candidate" && process.env.R04_ATOMIC==="1";
  assert(["control","candidate"].includes(arm!) && clearingSchema === 7);
  const first = 9n, second = 5n, entry = 100000n, mark = 92000n;
  const { payer, domain, read, vault, owner } = c;
  const f = await createCounterpartyFixture(c, 8, undefined, {
    lots: first, depth: 24n, collateral: 150000n,
    balances: [first*10520n, (first+second)*11020n, second*10520n],
  });
  const { A,B,C,maker,send,input,keys,cl,risk,settlement } = f;
  const r = await fundReceiver(c,f,76,owner,c.wallet,10n,110000n);
  const scale = quoteUnits.perAtom;
  const ip = async (key: Address) => getV03IsolatedDecoder(7).decode(await read(key));
  const rec = async (key: Address) => v.getExecutionRecordDecoder().decode(await read(key));
  const cash = async (key: Address) => getV03MarginDecoder(7).decode(await read(key)).cash;
  const pool = async () => v.getSettlementShardDecoder().decode(await read(settlement));
  const market = input(A).market;
  const insuranceVault = await c.k("ins_vault",c.num(8),c.e(c.mint));
  const counters = await marketFeeCounters(market);
  const pending = async () => (await Promise.all(counters.map(async address =>
    getFeeCounterDecoder().decode(await read(address)).pendingAtoms))).reduce((a,b)=>a+b,0n);
  const dest = {market:8,side:"long" as const,shard:await isolatedPositionShard(r.receiverPosition,8,16,7),index:0n};
  const passive = {...dest,shard:maker.shard};
  for (const page of [dest,passive]) {
    if (!await c.h.read(await riskPageAddress(page))) {
      for (const n of await riskDirectoryPath(page)) if (await c.h.read(n.address)) c.dirs.add(n.address);
      await c.prepare(page);
    }
  }
  await send("prepare receiver", [v.getPreparePositionRecordInstruction({
    payer, layout:input(A).layout, margin:r.receiver, position:r.receiverPosition, record:r.receiverRecord
  })]);
  for(const t of [A,C]) await send("prepare residual "+t.name, [
    v.getPrepareTraderResidualInstruction({payer,domain,margin:t.margin,residual:await traderEntitlement(c,t)})
  ]);
  const positions=[A.position,B.position,C.position,maker.position,r.receiverPosition];
  const initialVault=await c.token(vault), initialLedger=await cl();
  const initial = (await Promise.all(positions.map(ip))).reduce((s,p)=>s+p.cash,0n);
  const rows: object[]=[];
  async function check(label:string,q:bigint[],taken:bigint,fee:bigint,price:bigint) {
    const p=await Promise.all(positions.map(ip));
    const inventory=p.map(x=>x.core.q);
    assert.deepEqual(inventory,q,label);
    assert.equal(inventory.reduce((a,b)=>a+b,0n),0n);
    const claim=p.map(x=>x.core.q*price*scale-x.core.basis+x.core.trading+x.core.funding+x.core.checkpoint);
    const settled=await pool();
    const T=claim.reduce((a,b)=>a+b,0n);
    assert.equal(T, settled.poolSubatoms);
    assert.equal(settled.poolSubatoms,taken*(entry-mark)*scale);
    assert.equal(settled.dustSubatoms,0n);
    const fees=await pending();
    const ledger=await cl();
    assert.equal(ledger.activeAtoms-initialLedger.activeAtoms,-taken*(entry-mark));
    assert.equal(ledger.settlementAtoms-initialLedger.settlementAtoms,taken*(entry-mark));
    assert.equal(ledger.feeAtoms,initialLedger.feeAtoms);
    assert.equal(fees,fee);
    const returned=await cash(A.margin)+await cash(C.margin);
    assert.equal(returned,2500n*taken);
    assert.equal(p.reduce((s,x)=>s+x.cash,0n)+returned+T/scale+fee,initial);
    assert.equal(await c.token(vault),initialVault);
    assert.equal(await c.token(insuranceVault),1n);
    for (const [i,address] of [A.record,B.record,C.record,maker.record,r.receiverRecord].entries())
      assert.equal((await rec(address)).indexed,Number(inventory[i]!==0n),label);
    rows.push({label,inventory,positionCash:p.map(x=>x.cash),claims:claim.map(x=>x/scale),
      settlement:T/scale,returned,pendingFees:fees,receiverTrading:p[4].core.trading/scale});
  }
  const take = async(t:typeof A,page:Address,advance=0n) => {
    const p=await ip(t.position);
    const ix=v.getLiquidateIsolatedInstruction({payer,...input(t),position:t.position,...r,
      residual:await traderEntitlement(c,t),vault,closure:await individualClosure(c,t.position,p.core.generation),
      generation:p.core.generation,traderSequence:(await rec(t.record)).sequence,
      receiverSequence:(await rec(r.receiverRecord)).sequence+advance,
      policyRevision:getV03MarketRiskEntryDecoder(7).decode(await read(risk)).riskPolicyVersion});
    return {...ix,accounts:[...ix.accounts,...takeoverPages(settlement,[page,r.destKey])]};
  };
  await f.relay(A,B,entry,false,first);
  await check("first relay",[9n,-9n,0n,0n,0n],0n,360n,entry);
  await f.relay(C,B,entry,false,second);
  await check("second relay",[9n,-14n,5n,0n,0n],0n,560n,entry);
  await f.refresh(mark);
  await check("gap",[9n,-14n,5n,0n,0n],0n,560n,mark);
  await send("R04 first takeover",[await take(A,keys[0])]);
  const held = [0n,-14n,5n,0n,9n];
  await check("first takeover",held,9n,560n,mark);
  await send("R04 no room for second takeover",[await take(C,keys[2])],[],6011);
  await check("second held",held,9n,560n,mark);
  const quote = mark-1n;
  const seq = m.getPriceDecoder().decode(await read(maker.price)).sequence;
  await send("publish independent bid", [c.publish(maker,seq,quote)], [maker.signer]);
  async function build(size=4n,buy=false,limitDelta=0n,signer=owner) {
    const fee=(size*quote*2n+9999n)/10000n;
    const ix=await c.order(buy,size,size*quote+(buy?fee:-fee)+limitDelta,[size],false,
      [dest,passive],{nominees:[maker],traderSigner:signer,marketId:8,
        isolatedMargin:r.receiver,isolatedPosition:r.receiverPosition,fee});
    const data=Buffer.from(ix.data!);
    createHash("sha256").update("global:unwind_backstop").digest().copy(data,0,0,8);
    return {explicit:ix,exit:{...ix,data,accounts:[...ix.accounts!,{address:r.capacity,role:AccountRole.READONLY}]}};
  }
  const {explicit,exit}=await build();
  await send("R04 ordinary trade unavailable",[explicit],[owner],6005);
  if (arm==="candidate") {
    await send("R04 owner required",[(await build(4n,false,0n,B.signer)).exit],[B.signer],6001);
    await send("R04 direction",[(await build(1n,true)).exit],[owner],6020);
    await send("R04 no flip",[(await build(10n)).exit],[owner],6020);
    await send("R04 minimum proceeds",[(await build(4n,false,1n)).exit],[owner],6026);
    await check("intact after refusals",held,9n,560n,mark);
    if (atomic) {
      // Transaction order matters. A stale second instruction must revert the sale.
      await send("R04 stale joint plan",[exit,await take(C,keys[2])],[owner],6023);
      await check("rollback",held,9n,560n,mark);
      await send("R04 atomic pair",[exit,await take(C,keys[2],1n)],[owner]);
    } else {
      await send("R04 sell four",[exit],[owner]);
      await check("reduced",[0n,-14n,5n,4n,5n],9n,634n,mark);
      assert.equal((await ip(r.receiverPosition)).core.trading,-4n*scale);
      await send("R04 second takeover",[await take(C,keys[2])]);
    }
    await check("restored",[0n,-14n,0n,4n,10n],14n,634n,mark);
  }
  await c.main.flush();
  const tx=c.main.checks.filter(x=>x.label.includes("R04")).map((x:any)=>{
    assert(x.bytes<=4096 && x.loadedAccounts<=64 && x.computeUnits<=1400000 && x.version===1);
    assert.deepEqual(x.error,x.signatureWsError);
    return {label:x.label.split("R04 ")[1],error:x.error,bytes:x.bytes,keys:x.loadedAccounts,
      writable:x.writable,cu:x.computeUnits,feeLamports:x.feeLamports};
  });
  assert.equal(tx.length,arm==="candidate"?9:3);
  writeFileSync(c.dir+"/r04.json",c.serialized({arm,atomic,rows,tx,actions:c.main.checks.length})+"\n");
}
