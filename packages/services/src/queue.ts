import { createPublicKey, verify } from 'node:crypto';
import { VersionedTransaction } from '@solana/web3.js';
import { getBase58Decoder, getAddressEncoder, type Address } from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {Pool} from 'pg';
import { Rpc, integer } from '../../indexer/src/rpc.js';
import { json } from '../../indexer/src/events.js';
import * as v03 from '@rivalt/sdk/v03';
import {accountAuthorityValue,type AccountAuthority} from './account-authority.js';
import {assertFundingCursorWire,fundingCursorValue,type FundingCursorAuthority} from './v03-funding-original.js';
import {persistLiquidityInputs,type LiquidityInputs} from './liquidity-inputs.js';
import {liquidityPriceSequence,type LiquidityPriceAuthority} from './liquidity-authority.js';
import {declareDispatch,prepareDispatch,reserveDispatch} from './dispatch.js';

import {assertOrderOriginal,orderRevisionValue,type OrderRevisionAuthority} from './v03-order-original.js';

export const RESERVATION=20_000n;
export type Authority=AccountAuthority | LiquidityPriceAuthority | FundingCursorAuthority | OrderRevisionAuthority;
export function signedWire(wire:string,maxVersion:0|1=0) {
  const maximum=maxVersion===1?4096:1232;
  if(typeof wire!=='string' || wire.length>4*Math.ceil(maximum/3))throw new Error('Invalid transaction size');
  const bytes=Buffer.from(wire,'base64');if(bytes.length>maximum || bytes.toString('base64')!==wire)throw new Error('Noncanonical transaction');
  const tx=VersionedTransaction.deserialize(bytes);
  if(tx.message.version!==0&&!(maxVersion===1&&tx.message.version===1))throw new Error('Unsupported transaction version');
  if(tx.message.version===0&&(tx.message.addressTableLookups.length||bytes.length>1232))throw new Error('Only bounded static-account messages supported');
  if(!Buffer.from(tx.serialize()).equals(bytes))throw new Error('Noncanonical wire encoding');
  const message=tx.message.serialize(),keys=tx.message.staticAccountKeys.map(k=>k.toString());
  if(tx.signatures.length!==tx.message.header.numRequiredSignatures)throw new Error('Signature count');
  tx.signatures.forEach((sig,i)=>{
    const publicKey=createPublicKey({key:Buffer.concat([Buffer.from('302a300506032b6570032100','hex'),Buffer.from(getAddressEncoder().encode(tx.message.staticAccountKeys[i].address))]),format:'der',type:'spki'});
    if(!verify(null,message,publicKey,sig))throw new Error('Invalid signature');
  });
  return {tx,keys,signature:getBase58Decoder().decode(tx.signatures[0]),blockhash:tx.message.recentBlockhash};
}
// Older settlement workers did not persist the authority for a backing page.
// Its signed top-level instruction binds the venue, certificate and expected
// revision. A successful transaction must advance that certificate.
function signedBackingAuthority(wire:string):AccountAuthority|null {
  const {tx}=signedWire(wire,1);
  const message=tx.message,keys=message.staticAccountKeys;
  for(const ix of message.compiledInstructions){
    if(keys[ix.programIdIndex].address!==sdk.CLEARING_PROGRAM_ADDRESS ||
      sdk.hex(ix.data.slice(0,8))!==sdk.hex(sdk.CHECK_MARKET_BACKING_DISCRIMINATOR))continue;
    const accounts=Array.from(ix.accountKeyIndexes,index=>({address:keys[index].address,role:0 as const}));
    const parsed=sdk.parseCheckMarketBackingInstruction({programAddress:sdk.CLEARING_PROGRAM_ADDRESS,data:ix.data,accounts});
    return {kind:'backingRevision',venue:parsed.accounts.venue.address,account:parsed.accounts.certificate.address,value:parsed.data.revision.toString()};
  }
  return null;
}

// External ingress accepts only one wallet-owned financial action. No relay key
// or sponsorship is exposed by this API, and a wallet signature is never rebuilt.
export class Queue {
  constructor(readonly store:{pool:Pool;runId:string},readonly rpc:Rpc,readonly program:Address=sdk.CLEARING_PROGRAM_ADDRESS,readonly maxVersion:0|1=0,readonly marginLayout:sdk.MarginLayout='selected'){}
  async prepare(){await prepareDispatch(this.store.pool,this.store.runId);}
  async budget(name:string,wallet:string,cap:bigint){
    await this.store.pool.query('INSERT INTO service_budgets(run_id,name,wallet,cap) VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING',[this.store.runId,name,wallet,cap.toString()]);
    const r=(await this.store.pool.query('SELECT * FROM service_budgets WHERE run_id=$1 AND name=$2',[this.store.runId,name])).rows[0];
    if(r.wallet!==wallet || BigInt(r.cap)!==cap)throw new Error('Budget identity changed');
  }
  async put(id:string,wire:string,authority:Authority|null,budget:string|null=null,inputs?:LiquidityInputs){
    if(!/^[a-zA-Z0-9:._-]{1,160}$/.test(id))throw new Error('Invalid request identity');
    const signed=signedWire(wire,this.maxVersion);
    if(authority?.kind==='v03OrderRevision'){
      if(this.program!==v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS || inputs) throw Error('Wrong durable order queue');
      await assertOrderOriginal(signed.tx,authority);
    }
    if(authority?.kind==='v03FundingCursor'){
      if(this.program!==v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS)throw new Error('Wrong funding queue program');
      await assertFundingCursorWire(signed.tx,authority,Boolean(inputs));
    }
    const c=await this.store.pool.connect();
    try{
      await c.query('BEGIN');
      await c.query('SELECT pg_advisory_xact_lock(hashtextextended($1,0))',[`${this.store.runId}/intent/${id}`]);
      const old=(await c.query('SELECT * FROM service_intents WHERE run_id=$1 AND request_id=$2',[this.store.runId,id])).rows[0];
      if(old){if(old.wire!==wire)throw new Error('Idempotency key has different signed bytes');await c.query('COMMIT');return old;}
      if(budget){
        const row=(await c.query(`UPDATE service_budgets SET committed=committed+$3 WHERE run_id=$1 AND name=$2 AND wallet=$4 AND committed+spent+$3<=cap RETURNING *`,[this.store.runId,budget,RESERVATION.toString(),signed.keys[0]])).rows[0];
        if(!row)throw new Error('Operator budget exhausted or payer mismatch');
        const fee=await this.rpc.call('getFeeForMessage',[Buffer.from(signed.tx.message.serialize()).toString('base64'),{commitment:'confirmed'}]);
        if(fee.value===null || BigInt(integer(fee.value))>RESERVATION)throw new Error('Operator fee exceeds reserved budget');
      }
      const r=(await c.query(`INSERT INTO service_intents(run_id,request_id,signature,wire,blockhash,authority,budget) VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *`,[this.store.runId,id,signed.signature,wire,signed.blockhash,authority?json(authority):null,budget])).rows[0];
      await declareDispatch(c,this.store.runId,id,wire);
      if(inputs){
        const successor = typeof inputs.calculation==='object' && inputs.calculation!==null && 'kind' in inputs.calculation && inputs.calculation.kind==='v03-funding-report';
        if(successor ? this.program!==v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS : this.maxVersion!==1 || this.program!==sdk.CLEARING_PROGRAM_ADDRESS)throw new Error('Publisher provenance belongs to a different queue');
        await persistLiquidityInputs(c,this.store.runId,id,inputs,wire);
      }
      // PostgreSQL delivers this hint only after the signed bytes are committed.
      await c.query("SELECT pg_notify('rivalt_intents',$1)",[this.store.runId]);
      await c.query('COMMIT');return r;
    }catch(e){await c.query('ROLLBACK');throw e;}finally{c.release();}
  }
  async get(id:string){return (await this.store.pool.query('SELECT request_id,signature,status,attempts,result FROM service_intents WHERE run_id=$1 AND request_id=$2',[this.store.runId,id])).rows[0]??null;}
  async pending(){return (await this.store.pool.query(`SELECT request_id FROM service_intents WHERE run_id=$1 AND status IN ('pending','unresolved','expired-unexecuted') AND next_attempt<=now() ORDER BY next_attempt LIMIT 32`,[this.store.runId])).rows.map(r=>r.request_id as string);}
  async step(id:string){
    const c=await this.store.pool.connect();
    const requestLock=`${this.store.runId}/dispatch-original/${id}`;
    let owned=false,destroy=false;
    try{
      owned=(await c.query('SELECT pg_try_advisory_lock(hashtextextended($1,0)) AS acquired',[requestLock])).rows[0]?.acquired===true;
      if(!owned)return;
      await c.query('BEGIN');
      const r=(await c.query(`SELECT * FROM service_intents WHERE run_id=$1 AND request_id=$2 AND status IN ('pending','unresolved','expired-unexecuted') FOR UPDATE SKIP LOCKED`,[this.store.runId,id])).rows[0];
      if(!r){await c.query('COMMIT');return;}
      let blockhashFinalizedSlot:string|null=r.blockhash_finalized_slot??null;
      let observedValidity:{context:{slot:unknown};value:boolean}|undefined;
      if(r.status!=='expired-unexecuted') {
        // Observe lifetime even while another original holds the payer/account
        // reservation. Otherwise a queued hash can mature and expire entirely
        // behind that lock, losing the witness needed for safe retry progress.
        observedValidity=await this.rpc.call('isBlockhashValid',[r.blockhash,{commitment:'finalized'}]);
        const observedSlot=integer(observedValidity!.context.slot);
        if(observedValidity!.value===true&&(blockhashFinalizedSlot===null||observedSlot>BigInt(blockhashFinalizedSlot)))
          blockhashFinalizedSlot=observedSlot.toString();
        await c.query('SAVEPOINT admission');
        if(!await reserveDispatch(c,this.store.runId,id,r.wire)) {
          await c.query('ROLLBACK TO SAVEPOINT admission');
          // Let later independent work enter the bounded due-work list. This is
          // scheduling deferral, not an RPC attempt or a new economic outcome.
          await c.query("UPDATE service_intents SET next_attempt=now()+interval '250 milliseconds',blockhash_finalized_slot=$3 WHERE run_id=$1 AND request_id=$2",[this.store.runId,id,blockhashFinalizedSlot]);
          await c.query('COMMIT');return;
        }
        // Commit the observed lifetime with admission. A worker can die before
        // the next RPC (or before its outcome update), then restart after expiry.
        await c.query('UPDATE service_intents SET blockhash_finalized_slot=$3 WHERE run_id=$1 AND request_id=$2',
          [this.store.runId,id,blockhashFinalizedSlot]);
      }
      // Crash here or after send leaves the resource reservation durable. The
      // per-original session lock excludes a second worker across this commit.
      await c.query('COMMIT');
      await c.query('BEGIN');
      let status=r.status==='expired-unexecuted'?r.status:'unresolved',result:any=r.status==='expired-unexecuted'?r.result:null,release=false;
      try{
        const s=(await this.rpc.call('getSignatureStatuses',[[r.signature],{searchTransactionHistory:true}])).value[0];
        if(this.maxVersion===1&&s&&['confirmed','finalized'].includes(s.confirmationStatus))
          console.log(JSON.stringify({event:'executor-observed',runId:this.store.runId,requestId:id,signature:r.signature,
            commitment:s.confirmationStatus,at:Date.now()}));
        if(s?.confirmationStatus==='finalized'){
          const tx=await this.rpc.call('getTransaction',[r.signature,{commitment:'finalized',encoding:'json',maxSupportedTransactionVersion:this.maxVersion}]);
          if(tx?.meta && tx.transaction?.signatures?.[0]===r.signature && json(tx.meta.err)===json(s.err)){
            status=tx.meta.err===null?'finalized':'failed';result={slot:integer(tx.slot).toString(),fee:integer(tx.meta.fee).toString(),error:tx.meta.err};release=true;
          }
        }else if(!s){
          const valid=observedValidity??await this.rpc.call('isBlockhashValid',[r.blockhash,{commitment:'finalized'}]);
          const finalizedSlot=integer(valid.context.slot);
          if(valid.value===true&&(blockhashFinalizedSlot===null||finalizedSlot>BigInt(blockhashFinalizedSlot)))
            blockhashFinalizedSlot=finalizedSlot.toString();
          // false at finalized can mean "too new", not expired. A hash that was
          // never observed finalized-valid remains ambiguous after disappearance.
          const confirmed=valid.value===true?valid:await this.rpc.call('isBlockhashValid',[r.blockhash,{commitment:'confirmed'}]);
          const expired=valid.value===false&&confirmed.value===false&&blockhashFinalizedSlot!==null
            &&finalizedSlot>=BigInt(blockhashFinalizedSlot);
          const authority:Authority|null=r.authority??(expired && this.maxVersion===1 && id.startsWith('keeper:proof:')?signedBackingAuthority(r.wire):null);
          if(expired && authority){
            if(authority.kind==='liquidityPriceSequence') {
              if(this.maxVersion!==1)throw new Error('Canonical authority requires profile 4');
              const proof=await liquidityPriceSequence(this.rpc,authority,integer(valid.context.slot));
              if(proof.value.toString()===authority.value) {
                status='expired-unexecuted';result={slot:proof.slot.toString(),fee:null,error:null,economicEffect:'not-applied'};
              }
            }else{
            const a=await this.rpc.call('getAccountInfo',[authority.account,{encoding:'base64',commitment:'finalized',minContextSlot:integer(valid.context.slot)}]);
            if(a.value?.owner===this.program){
              const bytes=Buffer.from(a.value.data[0],'base64');
              if(authority.kind==='v03FundingCursor' && this.program!==v03.RIVALT_V03_CLEARING_PROGRAM_ADDRESS)throw new Error('Funding authority belongs to a different program');
              const value=authority.kind==='v03OrderRevision' ? await orderRevisionValue(authority,bytes) : authority.kind==='v03FundingCursor' ? await fundingCursorValue(authority,bytes) : await accountAuthorityValue(authority,bytes,this.marginLayout);
              // Unchanged authority rules out the economic effect, not a failed
              // landing/network fee hidden by incomplete history. Keep any fee
              // reservation until independent transaction evidence exists.
              if(value.toString()===authority.value){status='expired-unexecuted';result={slot:integer(a.context.slot).toString(),fee:null,error:null,economicEffect:'not-applied'};}
            }
            }
          }else if(confirmed.value===true&&r.status!=='expired-unexecuted'){
            // The INSERT was committed before this worker can broadcast. Lost
            // acknowledgements and process death only cause identical-byte retries.
            console.log(JSON.stringify({event:'executor-broadcast',runId:this.store.runId,requestId:id,signature:r.signature,at:Date.now()}));
            await this.rpc.call('sendTransaction',[r.wire,{encoding:'base64',skipPreflight:true,maxRetries:0}]);status='pending';
          }
        }
      }catch{ /* No negative inference from transport errors or absent history. */ }
      if(release && r.budget){
        const fee=BigInt(result.fee);if(fee>RESERVATION)throw new Error('Actual fee exceeds reservation');
        await c.query('UPDATE service_budgets SET committed=committed-$3,spent=spent+$4 WHERE run_id=$1 AND name=$2',[this.store.runId,r.budget,RESERVATION.toString(),fee.toString()]);
      }
      if(release||status==='expired-unexecuted')
        await c.query('DELETE FROM service_dispatch_access WHERE run_id=$1 AND request_id=$2',[this.store.runId,id]);
      await c.query("UPDATE service_intents SET status=$3,result=$4,attempts=attempts+1,updated_at=now(),next_attempt=now()+interval '1 second',blockhash_finalized_slot=$5 WHERE run_id=$1 AND request_id=$2",[this.store.runId,id,status,result?json(result):null,blockhashFinalizedSlot]);
      await c.query('COMMIT');
    }catch(e){await c.query('ROLLBACK');throw e;}finally{
      if(owned)try{await c.query('SELECT pg_advisory_unlock(hashtextextended($1,0))',[requestLock]);}catch{destroy=true;}
      c.release(destroy);
    }
  }
}
