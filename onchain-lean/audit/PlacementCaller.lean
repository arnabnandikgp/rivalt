import Owner
import PlaceWire

/-! Synthetic caller for signed placement depth checks only. Forward the
ten fixed accounts and, for a packed creation, the two test witnesses. -/
namespace PlacementCaller
open LeanSVM Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  check (n == 11 || n == 13)
  let (actor,domain,signing,market,state,risk,layout,ma,record,ix,_) ← Input.parse9 input
  let order ← AccountView.nextCursor record
  let tail ← AccountView.nextCursor order
  let packed := n == 13
  let clearing ← if packed then Input.skipAccounts tail 2 else pure tail
  requireNonDup clearing
  let id := AccountView.keyPtr clearing
  check ((← loadU64 id 0) == 0xa7cd9a7cc83284ad)
  check ((← loadU64 id 8) == 0x7171a91ef9fe2db5)
  check ((← loadU64 id 16) == 0x9d96e8aa0e4e30bf)
  check ((← loadU64 id 24) == 0xcdc01fd5d76d1a56)
  requireKeyEq (AccountView.ownerPtr ma) id
  requireSigner actor
  check (ix.len >= 152 && ix.len <= 292)
  check ((← loadU64 ix.ptr 0) == Program.PlaceWire.tag packed)
  let buf ← stackAlloc 904
  let metas := buf+40
  let infos := buf+232
  CPI.writeMeta metas actor 0 1
  CPI.writeMeta (metas+16) domain 0 0
  CPI.writeMeta (metas+32) signing 0 0
  CPI.writeMeta (metas+48) market 0 0
  CPI.writeMeta (metas+64) state 0 0
  CPI.writeMeta (metas+80) risk 0 0
  CPI.writeMeta (metas+96) layout 0 0
  CPI.writeMeta (metas+112) ma 1 0
  CPI.writeMeta (metas+128) record 1 0
  CPI.writeMeta (metas+144) order 1 0
  CPI.writeAccountInfo infos actor
  CPI.writeAccountInfo (infos+56) domain
  CPI.writeAccountInfo (infos+112) signing
  CPI.writeAccountInfo (infos+168) market
  CPI.writeAccountInfo (infos+224) state
  CPI.writeAccountInfo (infos+280) risk
  CPI.writeAccountInfo (infos+336) layout
  CPI.writeAccountInfo (infos+392) ma
  CPI.writeAccountInfo (infos+448) record
  CPI.writeAccountInfo (infos+504) order
  if packed then
    let position ← AccountView.nextCursor tail
    CPI.writeMeta (metas+160) tail 0 0
    CPI.writeMeta (metas+176) position 1 0
    CPI.writeAccountInfo (infos+560) tail
    CPI.writeAccountInfo (infos+616) position
    CPI.writeInstruction buf id metas 12 ix.ptr ix.len
    let rc ← sysInvokeSignedC buf infos 12 0 0
    SolanaM.require (rc == 0) rc
  else
    CPI.writeInstruction buf id metas 10 ix.ptr ix.len
    let rc ← sysInvokeSignedC buf infos 10 0 0
    SolanaM.require (rc == 0) rc

end PlacementCaller
