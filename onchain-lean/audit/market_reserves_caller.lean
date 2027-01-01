import Owner

/-! Local test caller used only to check the twelve-account initialization
at depth two with the same transaction privileges. -/
namespace MarketReservesCaller
open LeanSVM Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  check ((← Input.numAccounts input) == 13)
  let g := Input.firstAccount input
  let cfg ← AccountView.nextCursor g
  let domain ← AccountView.nextCursor cfg
  let market ← AccountView.nextCursor domain
  let mint ← AccountView.nextCursor market
  let auth ← AccountView.nextCursor mint
  let vault ← AccountView.nextCursor auth
  let ins ← AccountView.nextCursor vault
  let fees ← AccountView.nextCursor ins
  let pool ← AccountView.nextCursor fees
  let token ← AccountView.nextCursor pool
  let sys ← AccountView.nextCursor token
  let clearing ← AccountView.nextCursor sys
  let after ← AccountView.nextCursor clearing
  requireSigner g
  requireWritable g
  requireNonDup clearing
  let id := AccountView.keyPtr clearing
  check ((← loadU64 id 0) == 0xa7cd9a7cc83284ad)
  check ((← loadU64 id 8) == 0x7171a91ef9fe2db5)
  check ((← loadU64 id 16) == 0x9d96e8aa0e4e30bf)
  check ((← loadU64 id 24) == 0xcdc01fd5d76d1a56)
  check ((← rawLoadU64 after) == 8)
  check ((← loadU64 (after+8) 0) == 0x488daa5f40851cb9)
  requireNonDup cfg
  requireNonDup domain
  requireNonDup market
  requireNonDup mint
  requireNonDup auth
  requireNonDup vault
  requireNonDup ins
  requireNonDup fees
  requireNonDup pool
  requireNonDup token
  requireNonDup sys
  let buf ← stackAlloc 904
  let metas := buf+40
  let infos := buf+232
  CPI.writeMeta (metas+0) g 1 1
  CPI.writeMeta (metas+16) cfg 0 0
  CPI.writeMeta (metas+32) domain 0 0
  CPI.writeMeta (metas+48) market 0 0
  CPI.writeMeta (metas+64) mint 0 0
  CPI.writeMeta (metas+80) auth 0 0
  CPI.writeMeta (metas+96) vault 1 0
  CPI.writeMeta (metas+112) ins 1 0
  CPI.writeMeta (metas+128) fees 1 0
  CPI.writeMeta (metas+144) pool 1 0
  CPI.writeMeta (metas+160) token 0 0
  CPI.writeMeta (metas+176) sys 0 0
  CPI.writeAccountInfo (infos+0) g
  CPI.writeAccountInfo (infos+56) cfg
  CPI.writeAccountInfo (infos+112) domain
  CPI.writeAccountInfo (infos+168) market
  CPI.writeAccountInfo (infos+224) mint
  CPI.writeAccountInfo (infos+280) auth
  CPI.writeAccountInfo (infos+336) vault
  CPI.writeAccountInfo (infos+392) ins
  CPI.writeAccountInfo (infos+448) fees
  CPI.writeAccountInfo (infos+504) pool
  CPI.writeAccountInfo (infos+560) token
  CPI.writeAccountInfo (infos+616) sys
  CPI.writeInstruction buf id metas 12 (after+8) 8
  let rc ← sysInvokeSignedC buf infos 12 0 0
  SolanaM.require (rc == 0) rc

end MarketReservesCaller
