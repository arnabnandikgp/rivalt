import * as sdk from '@rivalt/sdk';
import {accountCheck,present,type AccountState} from './account-projection.js';
import type {AccountEvent} from './account-events.js';

const scale=1_000_000_000n;
const next=(value:string)=>String(BigInt(value)+1n);

export function projectBackedClosedClaims(state: AccountState,event: AccountEvent,artifactSet?:string) {
  const data=event.data, venue=present(state.venue,'active venue'), safety=present(state.safety,'venue safety');
  accountCheck(artifactSet===sdk.LISTED_DEFAULT_ARTIFACT_SET && venue.profileVersion===7 &&
    safety.mode===1 && !safety.paused,'active listed claims');
  const markets: number[]=data.markets, ids: string[]=data.memberIds;
  accountCheck(markets.length>0 && markets.every((id,i)=>!i || markets[i-1]<id) &&
    ids.includes(data.targetId) && ids.length===data.finalCash.length &&
    ids.every((id,i)=>!i || BigInt(ids[i-1])<BigInt(id)),'closed payment participants');

  const net=new Map(markets.map(m=>[m,0n]));
  const seen=new Set<string>();
  for(const key of state.members) {
    const root=state.roots[key], packed=state.listedPositions?.[key];
    const extra=packed?sdk.decodeListedRecords(Buffer.from(packed,'hex'),sdk.listedMarginCapacity(root),true).records:[];
    const positions=[...root.positions.map((p,market)=>({...p,market})),...extra];
    const selected=positions.some(p=>net.has(p.market) && (BigInt(p.lots)!==0n || BigInt(p.virtualScaled)!==0n));
    const member=ids.indexOf(root.id);
    accountCheck(selected===(member>=0),'complete closed creditor set');
    if(!selected) continue;
    accountCheck(root.reserved==='0' && positions.every(p=>BigInt(p.lots)===0n),'flat payment participants');
    let cash=BigInt(root.cash);
    for(const p of positions) {
      const claim=BigInt(p.virtualScaled);
      if(!claim) continue;
      accountCheck(net.has(p.market) && claim%scale===0n,'whole closed payment');
      cash+=claim/scale;
      net.set(p.market,net.get(p.market)!+claim/scale);
    }
    accountCheck(cash>=0n && String(cash)===data.finalCash[member],'backed final cash');
    root.cash=String(cash);
    root.nonce=next(root.nonce);root.stateVersion=next(root.stateVersion);
    for(const p of root.positions) p.virtualScaled='0';
    if(extra.length) {
      const header=Buffer.from(packed!,'hex').subarray(0,18);
      header.writeUInt16LE(0,16);
      state.listedPositions![key]=header.toString('hex');
    }
    seen.add(root.id);
  }
  accountCheck(seen.size===ids.length,'every paid member');
  for(const [m,atoms] of net) {
    if(m<2) {
      const ledger=present(Object.values(state.ledgers).find(l=>l.marketIndex===m),'affected inline ledger');
      accountCheck(BigInt(ledger.settlement)===atoms,'closed ledger balance');
      ledger.settlement='0';ledger.version=next(ledger.version);ledger.liabilityVersion=next(ledger.liabilityVersion);
    } else {
      const book=present(Object.values(state.listedBooks??{}).find(b=>state.listings?.[b.listing]?.marketId===m),'affected listed book');
      accountCheck(BigInt(book.settlement)===atoms && book.grossLots==='0','closed listed balance');
      book.settlement='0';
    }
  }
}
