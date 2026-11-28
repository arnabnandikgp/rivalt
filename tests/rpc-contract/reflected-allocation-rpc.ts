// Meter the complete ranked allocation on synthetic frozen terms without touching custody.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {writeFileSync} from 'node:fs';
import {AccountRole,address} from '@solana/kit';
import {openCanonicalRpcHarness} from './canonical-rpc-harness.js';
import {payerKey} from './harness.js';
import {encodeProof,reference,u32,type Probe} from './indexed-default-history.js';

const payer=await payerKey(), program=address('sDPXvpEPwCzVKHdpxntiM1khVvtCj2V6ozCr5euajBi');
const directory=process.env.RIVALT_RUN_DIR!;
const {h,rpc,ws,checks}=await openCanonicalRpcHarness(process.env.RIVALT_RPC_URL!,process.env.RIVALT_WS_URL!,directory,
  {instructionConformance:()=>false,computeUnitLimit:()=>1_400_000,heapSize:()=>256*1024});
const u16=(value:number)=>{const b=Buffer.alloc(2); b.writeUInt16LE(value); return b;};
const u64=(value:number)=>{const b=Buffer.alloc(8); b.writeBigUInt64LE(BigInt(value)); return b;};
try {
  const reserveTie=process.env.RIVALT_PROOF_SCOPE==='reserve-indexed-default';
  const episode=reserveTie?2:1;
  const data=reference<Probe>({priority_episode:episode,reflected:!reserveTie,reserve_tie:reserveTie});
  assert.equal(data.proof.totalPlans,100);
  assert.equal(data.proof.protectedPlans,70);
  const name=reserveTie?'inspect_half_atom_priority':'inspect_market_priority';
  const prefix=[createHash('sha256').update('global:'+name).digest().subarray(0,8),
    u32(3),...[13,18,23].map(u16),u32(3),...[1,1,reserveTie?1:0].map(u64),u64(episode),u32(data.rows.length)];
  for(const [i,[cash,claims]] of data.rows.entries()) {
    prefix.push(u32(cash),u32(claims.length));
    for(const [m,claim] of claims.entries()) {
      const cell=Buffer.alloc(7),[lots,eligible]=data.positions[i][m];
      cell.writeInt32LE(claim); cell.writeInt8(lots,4); cell.writeUInt16LE(eligible,5);
      prefix.push(cell);
    }
  }
  const submit=(label:string,selected:number,error?:number)=>h.send(label,[{programAddress:program,
    accounts:[{address:payer.address,role:AccountRole.READONLY_SIGNER}],
    data:Buffer.concat([...prefix,encodeProof({...data.proof,selected})])}],[],error);
  const winner=data.proof.selected;
  const rival=reserveTie?12:winner===140?143:140;
  if(reserveTie) {
    assert.equal(winner,15);
    assert.deepEqual(data.proof.spent,[1,1,0]);
    assert.deepEqual(data.proof.cash,[0,0,1,0,0,0,0,8,7]);
  } else assert([140,143].includes(winner));
  await submit(reserveTie?'refuse the extra insurance draw':'refuse the competing member allocation',rival,6016);
  await submit('verify funded allocation on synthetic frozen terms',winner);
  assert(checks.every(check=>check.ws));
  const signature=String(checks.at(-1)!.signature);
  const tx=await rpc.call('getTransaction',[signature,{commitment:'finalized',maxSupportedTransactionVersion:1}]);
  assert.equal(tx.meta.returnData.programId,program);
  assert.deepEqual(Buffer.from(tx.meta.returnData.data[0],'base64'),Buffer.concat([u32(data.rows.length),...data.proof.cash.map(u64)]));
  writeFileSync(directory+'/allocation.json',JSON.stringify({cash:data.proof.cash,checks},null,2)+'\n');
  console.log('Verified frozen allocation',data.proof.cash,tx.meta.computeUnitsConsumed);
} finally {ws.close();}
