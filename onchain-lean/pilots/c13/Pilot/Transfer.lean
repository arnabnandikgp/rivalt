import Examples.CheckedDeposit
import Examples.VaultTransfer

/-! Expose the original signer and token accounts directly to the compiler.
Compare lengths to their pre-operation snapshots before invoking SPL. -/
set_option autoImplicit false
namespace Pilot.Transfer
open LeanSVM

@[inline] def confirm (a : AccountView) (len : UInt64) : SolanaM Unit := do
  SolanaM.require ((← AccountView.dataLen a) == len) Err.invalidAccountData

@[inline] def deposit (token wallet mint vault owner : AccountView)
    (nt nw nm nv no amount : UInt64) : SolanaM Unit := do
  confirm token nt
  confirm wallet nw
  confirm mint nm
  confirm vault nv
  confirm owner no
  CPI.checkTokenProg token
  Examples.CheckedDeposit.direct token wallet mint vault owner amount 6

open LeanSVM.CPI in
@[inline] def signedIssue (tokProg source mint dest authority : AccountView)
    (amount : UInt64) (decimals : UInt8) (group : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 344
  let metas := buf + 40
  let infos := buf + 104
  let data  := buf + 328
  storeU8  data 0 12
  storeU64 data 1 amount
  storeU8  data 9 decimals
  writeMeta metas        source    1 0
  writeMeta (metas + 16) mint      0 0
  writeMeta (metas + 32) dest      1 0
  writeMeta (metas + 48) authority 0 1
  writeAccountInfo infos         source
  writeAccountInfo (infos + 56)  mint
  writeAccountInfo (infos + 112) dest
  writeAccountInfo (infos + 168) authority
  writeInstruction buf (AccountView.keyPtr tokProg) metas 4 data 10
  let rc ← sysInvokeSignedC buf infos 4 group 1
  SolanaM.require (rc == 0) rc

@[inline] def withdraw (token vault mint wallet auth : AccountView)
    (nt nv nm nw na amount : UInt64) (domain : Ptr) : SolanaM Unit := do
  confirm token nt
  confirm vault nv
  confirm mint nm
  confirm wallet nw
  confirm auth na
  let id ← loadU16 domain 10
  let bump ← loadU8 domain 77
  let cfg := id.toUInt64 ||| (bump.toUInt64 <<< (32 : UInt64))
  let p ← stackAlloc 128
  let _ ← Examples.VaultTransfer.stage p vault mint wallet auth cfg
  signedIssue token vault mint wallet auth amount 6 (p + 112)

end Pilot.Transfer
