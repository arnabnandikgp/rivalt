import LaneCashPool

/-! Schema-7 maker capital adjustment on the local unified profile. -/
namespace Program.LaneCash
open LeanSVM Owner

@[inline] def withdraw (ctx m p l b r n : Ptr) : SolanaM Unit := do
  let cash ← LaneCashRisk.prepare ctx p l b n
  let free ← loadU64 m 83
  SolanaM.require (free <= 1000000000000000-n) 6009
  storeU64 m 83 (free+n)
  storeU64 p 45 cash
  storeU64 p 149 (← loadU64 ctx 464)
  let revision ← LaneCashPool.post ctx p
  if revision != 0 || (← LaneCashPool.changed ctx p) then
    LaneCashPool.claim ctx m p r revision
  memcpy (p+81) (ctx+160) 48

@[noinline] def migrate (ctx a r p extra : Ptr) : SolanaM Unit := do
  Tick.after ctx r p a (← loadU64 p 45)
  Collect.finish ctx
  SolanaM.require (extra == 0) 6028
  Tick.migrate ctx a r
  bump r 108
  Release.changed ctx r

@[inline] def run (domain ma lane pos budget layout rec ix pid count : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr pos
  let l := AccountView.dataPtr lane
  let b := AccountView.dataPtr budget
  let a := AccountView.dataPtr layout
  let r := AccountView.dataPtr rec
  let extra ← LaneCashGuard.witnesses rec count
  SolanaM.require ((← loadU64 m 101) == (← loadU64 ix 17) &&
    (← loadU64 r 108) == (← loadU64 ix 25)) 6023
  let ctx ← stackAlloc 472
  storeU64 ctx 0 pid
  storeU64 ctx 8 domain
  storeU64 ctx 16 (AccountView.keyPtr pos)
  Collect.start ctx (← AccountView.nextCursor rec) (count-9)
  LaneCashRisk.previous ctx p r a
  let prior ← loadU64 p 149
  let n ← loadU64 ix 8
  let into := (← loadU8 ix 16) == 1
  if into then
    move (m+83) (p+45) n
    memcpy (ctx+160) (p+81) 48
  else
    withdraw ctx m p l b r n
  migrate ctx a r p extra
  bump l 166
  bump m 101
  if (← loadU64 p 149) != prior then LaneCashPool.fraction ctx p r prior
  if into then emit ma ma pos n 2 else emit ma pos ma n 2
  LaneStart.logBudget b m lane (← loadU64 p 45)

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 9) Err.notEnoughAccountKeys
  SolanaM.require (count <= 255) 6011
  let (o,d,reg,ma,lane,pos,b,layout,rec,ix,pid) ← Input.parse9 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x00b4f95295221f18)
  LaneCashGuard.accounts o d reg ma lane pos b layout rec pid
  SolanaM.require (ix.len >= 33 && (← loadU8 ix.ptr 16) <= 1) Err.invalidInstructionData
  run d ma lane pos b layout rec ix.ptr pid count

end Program.LaneCash
