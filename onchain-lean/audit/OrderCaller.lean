import Owner

/-! Local test only. Forward a signed close instruction to the pinned clearing
program so the bank executes the instruction at depth two. -/
namespace OrderCaller
open LeanSVM Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  check ((← Input.numAccounts input) == 3)
  let (payer,page,clearing,ix,_) ← Input.parse3 input
  requireSigner payer
  requireWritable payer
  requireNonDup page
  requireWritable page
  requireNonDup clearing
  let id := AccountView.keyPtr clearing
  check ((← loadU64 id 0) == 0xa7cd9a7cc83284ad)
  check ((← loadU64 id 8) == 0x7171a91ef9fe2db5)
  check ((← loadU64 id 16) == 0x9d96e8aa0e4e30bf)
  check ((← loadU64 id 24) == 0xcdc01fd5d76d1a56)
  requireKeyEq (AccountView.ownerPtr page) id
  check (ix.len == 8)
  check ((← loadU64 ix.ptr 0) == 0x089de72dc9be95ca)
  let buf ← stackAlloc 184
  let metas := buf+40
  let infos := buf+72
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) page 1 0
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) page
  CPI.writeInstruction buf id metas 2 ix.ptr ix.len
  let rc ← sysInvokeSignedC buf infos 2 0 0
  SolanaM.require (rc == 0) rc

end OrderCaller
