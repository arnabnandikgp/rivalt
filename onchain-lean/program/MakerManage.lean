import MakerInit
import MakerPublish

/-! Maker v1 book reconfiguration in the local pricing profile. The controller
is a clearing PDA. Authorization is for the signed invocation, including CPI. -/
namespace Program.MakerManage
open LeanSVM Owner

@[noinline] def controller (ctrl capital : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 128
  storeU64 p 32 0x74635f72656b616d
  storeU16 p 40 0x6c72
  seed p 0 (p+32) 10
  seed p 16 capital 32
  storeU64 p 48 0xa7cd9a7cc83284ad
  storeU64 p 56 0x7171a91ef9fe2db5
  storeU64 p 64 0x9d96e8aa0e4e30bf
  storeU64 p 72 0xcdc01fd5d76d1a56
  check ((← tryFindProgramAddress p 2 (p+48) (p+80) (p+112)) == 0)
  requireKeyEq (p+80) (AccountView.keyPtr ctrl) Err.invalidSeeds

@[noinline] def prepare (who ctrl book pid len count : Ptr) : SolanaM Unit := do
  requireSigner who
  requireNonDup ctrl
  requireSigner ctrl
  requireWritable book 2000
  MakerPublish.book book pid
  let b := AccountView.dataPtr book
  controller ctrl (b+106)
  requireKeyEq (b+10) (AccountView.keyPtr who) 2001
  SolanaM.require (len >= 485) Err.invalidInstructionData
  SolanaM.require (count == 3) 6000

@[noinline] def write (book ix epoch : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr book
  memcpy (b+142) (ix+445) 40
  storeU64 b 182 (epoch+1)
  memcpy (b+190) (ix+16) 429
  MakerInit.emit book

@[noinline] def configure (book ix : Ptr) : SolanaM Unit := do
  let epoch ← loadU64 (AccountView.dataPtr book) 182
  SolanaM.require (epoch == (← loadU64 ix 8)) 6003
  MakerCurve.validate (ix+16)
  MakerCurve.updater (ix+445) (← loadU64 ix 477)
  SolanaM.require (epoch != 0xffffffffffffffff) 6003
  write book ix epoch

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 3) Err.notEnoughAccountKeys
  let (who,ctrl,book,ix,pid) ← Input.parse3 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x2458964f36838da8)
  prepare who ctrl book pid ix.len count
  configure book ix.ptr

end Program.MakerManage
