import Owner

/-! Local test only. Forward a signed individual initialization to the pinned clearing
program so the bank executes the instruction at depth two. -/
namespace StartCaller
open LeanSVM Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  check ((← Input.numAccounts input) == 5)
  let (payer,ma,dst,sys,clearing,ix,_) ← Input.parse5 input
  requireSigner payer
  requireWritable payer
  requireNonDup ma
  requireNonDup dst
  requireNonDup sys
  CPI.checkSystemProg sys
  requireWritable dst
  requireNonDup clearing
  let id := AccountView.keyPtr clearing
  check ((← loadU64 id 0) == 0xa7cd9a7cc83284ad)
  check ((← loadU64 id 8) == 0x7171a91ef9fe2db5)
  check ((← loadU64 id 16) == 0x9d96e8aa0e4e30bf)
  check ((← loadU64 id 24) == 0xcdc01fd5d76d1a56)
  requireKeyEq (AccountView.ownerPtr ma) id
  check (ix.len == 16)
  check ((← loadU64 ix.ptr 0) == 0xd2e9f78f79487bcd)
  let buf ← stackAlloc 328
  let metas := buf+40
  let infos := buf+104
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) ma 0 0
  CPI.writeMeta (metas+32) dst 1 0
  CPI.writeMeta (metas+48) sys 0 0
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) ma
  CPI.writeAccountInfo (infos+112) dst
  CPI.writeAccountInfo (infos+168) sys
  CPI.writeInstruction buf id metas 4 ix.ptr ix.len
  let rc ← sysInvokeSignedC buf infos 4 0 0
  SolanaM.require (rc == 0) rc

end StartCaller
