import Owner

/-! Local test only. Forward a signed fee counter initialization to the pinned clearing
program so the bank executes the instruction at depth two. -/
namespace FeeOpenCaller
open LeanSVM Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  check ((← Input.numAccounts input) == 5)
  let (payer,market,dst,sys,clearing,ix,_) ← Input.parse5 input
  requireSigner payer
  requireWritable payer
  requireNonDup market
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
  requireKeyEq (AccountView.ownerPtr market) id
  check (ix.len == 9)
  check ((← loadU64 ix.ptr 0) == 0x5ad611bbac9d9d7f)
  let buf ← stackAlloc 328
  let metas := buf+40
  let infos := buf+104
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) market 0 0
  CPI.writeMeta (metas+32) dst 1 0
  CPI.writeMeta (metas+48) sys 0 0
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) market
  CPI.writeAccountInfo (infos+112) dst
  CPI.writeAccountInfo (infos+168) sys
  CPI.writeInstruction buf id metas 4 ix.ptr ix.len
  let rc ← sysInvokeSignedC buf infos 4 0 0
  SolanaM.require (rc == 0) rc

end FeeOpenCaller
